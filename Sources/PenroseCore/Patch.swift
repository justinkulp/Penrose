/// Local verdict for inserting one tile. Only .mismatch can be waived.
public enum Verdict: Equatable, Sendable {
    case legal, mismatch, blocked
}

/// Immutable geometry and matching index for the current tabletop. During
/// a drag, construct this once without the lifted tile and reuse on hover.
public struct Patch: Sendable {
    public let boundary: [Edge]
    public let mismatchedEdges: [Edge]
    public let mismatchedVertices: [Vertex]

    private let family: Family?
    private let markings: LocalMarkings?
    package let incompatibleStars: [Vertex]
    private let boyle: BoylePatch?
    private let shapes: [Shape]
    private let open: [Span: Edge]
    private let stars: [Vertex: Star]
    private let heads: [Vertex: Bool]
    private let conflicts: Set<Vertex>

    public init(_ tiles: [Tile]) {
        family = tiles.first?.kind.family
        if let family, family.isBoyle {
            let marked = BoylePatch(tiles.filter { $0.kind.family == family })
            boyle = marked
            markings = nil
            incompatibleStars = []
            boundary = marked.boundary
            mismatchedEdges = marked.mismatchedEdges
            mismatchedVertices = marked.mismatchedVertices
            shapes = []
            open = [:]
            stars = [:]
            heads = [:]
            conflicts = []
            return
        }
        boyle = nil
        let local = family?.hasA1Markings == true ? LocalMarkings(tiles) : nil
        markings = local
        shapes = tiles.map(Shape.init)
        var open = [Span: Edge]()
        var badEdges = [Edge]()
        var heads = [Vertex: Bool]()
        var conflicts = Set<Vertex>()
        var badVertices = [Vertex]()
        var stars = [Vertex: Star]()
        for shape in shapes {
            for (i, edge) in shape.edges.enumerated() {
                if let family, !family.isPenrose {
                    stars[edge.a, default: Star()].add(shape.edges, i)
                }
                if let previous = open.removeValue(forKey: Span(edge.b, edge.a)) {
                    if previous.tag != -edge.tag { badEdges.append(previous) }
                } else {
                    open[Span(edge.a, edge.b)] = edge
                }
                if family == .kites {
                    let isHead = edge.tag < 0
                    if let old = heads[edge.a], old != isHead, conflicts.insert(edge.a).inserted {
                        badVertices.append(edge.a)
                    }
                    heads[edge.a] = isHead
                }
            }
        }
        self.open = open
        if let family, !family.isPenrose {
            for (vertex, star) in stars where !star.fits(family) { badVertices.append(vertex) }
        }
        incompatibleStars = family?.isPenrose == false ? badVertices : []
        if let local {
            badEdges += local.brokenEdges
            let existing = Set(badVertices)
            badVertices += local.broken.filter { !existing.contains($0) }
        }
        self.stars = stars
        self.heads = heads
        self.conflicts = conflicts
        // Keep a stable traversal order when several edges are equally close.
        boundary = shapes.flatMap(\.edges).filter { open[Span($0.a, $0.b)] != nil }
        mismatchedEdges = badEdges
        mismatchedVertices = badVertices
    }

    public func check(_ tile: Tile) -> Verdict {
        guard family == nil || tile.kind.family == family else { return .blocked }
        if let boyle { return boyle.check(tile) }
        let candidate = Shape(tile)
        let geometry = checkFootprint(candidate)
        guard geometry == .legal else { return geometry }
        return markings?.accepts(tile, edges: candidate.edges) == false ? .mismatch : .legal
    }

    private func checkFootprint(_ candidate: Shape) -> Verdict {
        if shapes.contains(where: { $0.blocks(candidate) }) { return .blocked }

        for (i, edge) in candidate.edges.enumerated() {
            if let family, !family.isPenrose, var star = stars[edge.a] {
                star.add(candidate.edges, i)
                if !star.fits(family) { return .mismatch }
            }
            if let back = open[Span(edge.b, edge.a)], back.tag != -edge.tag {
                return .mismatch
            }
            if let wasHead = heads[edge.a], wasHead != (edge.tag < 0) || conflicts.contains(edge.a) {
                return .mismatch
            }
        }
        return .legal
    }

    /// Glue an edge of the requested kind in reverse to the exposed edge,
    /// putting the new tile on its right. Test the footprint first, then
    /// enumerate its marked fits. A single footprint can have several keys.
    public func placements(on edge: Edge, kind: Kind, strict: Bool) -> [Tile] {
        guard kind.family == family else { return [] }
        if let boyle { return boyle.placements(on: edge, kind: kind, strict: strict) }
        let faces = footprints(on: edge, kind: kind, strict: strict)
        guard let markings else { return faces }
        if strict { return faces.flatMap { markings.candidates(for: $0) } }

        // Defect mode also offers every free rotation, whether or not the
        // markings agree. Keep distinct marked fits that require a stored key.
        return faces.flatMap { face -> [Tile] in
            let period = kind.matchingOrientationCount
            let free = face.edges.compactMap { side -> Tile? in
                guard side.direction % period == face.turn else { return nil }
                return Tile(kind, at: side.a, turn: side.direction)
            }
            guard checkFootprint(Shape(face)) == .legal else { return free }
            let extra = markings.candidates(for: face).filter { fit in
                !free.contains { AmmannGrid.sameMarkedTile($0, fit) }
            }
            return free + extra
        }
    }

    /// Geometry probe for independent star tests. Never a placement verdict.
    package func starFootprints(on edge: Edge, kind: Kind) -> [Tile] {
        guard kind.family == family, kind.family.hasA1Markings else { return [] }
        return footprints(on: edge, kind: kind, strict: true)
    }

    private func footprints(on edge: Edge, kind: Kind, strict: Bool) -> [Tile] {
        guard open[Span(edge.a, edge.b)] == edge else { return [] }
        var matches = [Tile]()
        var defects = [Tile]()
        let template = Tile(kind)
        let target = edge.reversed.direction
        var seen = Set<Int>()
        for side in template.edges {
            if strict && side.tag != -edge.tag { continue }
            if family == .kites && abs(side.tag) != abs(edge.tag) { continue }
            // The unmarked regular polygons have one fit per side. A
            // rhombus has two distinct fits, related by reflection.
            let turn = modulo(target - side.direction, kind.matchingOrientationCount)
            guard seen.insert(turn).inserted else { continue }
            let rotated = Tile(kind, turn: turn)
            guard let join = rotated.edges.first(where: { $0.direction == target }) else { continue }
            let snapped = rotated.translated(by: edge.b - join.a)
            switch checkFootprint(Shape(snapped)) {
            case .legal: matches.append(snapped)
            case .mismatch:
                if !strict { defects.append(snapped) }
            case .blocked: break
            }
        }
        return matches + defects
    }
}

/// Directed key independent of the markings.
private struct Span: Hashable {
    let a, b: Vertex
    init(_ a: Vertex, _ b: Vertex) { self.a = a; self.b = b }
}

private struct Shape: Sendable {
    let edges: [Edge]
    let pieces: [[Edge]]

    init(_ tile: Tile) {
        let e = tile.edges
        edges = e
        if tile.kind == .dart {
            // Split the concave polygon along the symmetry axis, vertex 0→2.
            let axis = Edge(a: e[0].a, b: e[2].a, tag: 0, direction: mod10(tile.turn + 1))
            pieces = [[e[0], e[1], axis.reversed], [axis, e[2], e[3]]]
        } else {
            pieces = [e]
        }
    }

    func blocks(_ other: Shape) -> Bool {
        // Two lattice projections give an exact rejection for distant tiles.
        let delta = edges[0].a - other.edges[0].a
        if delta.isDistant { return false }
        if hasPartialContact(edges, other.edges) || hasPartialContact(other.edges, edges) {
            return true
        }
        for a in pieces {
            for b in other.pieces where !separated(a, b) && !separated(b, a) {
                return true
            }
        }
        return false
    }

    /// Separating-axis test for open convex pieces. Contact along an edge is allowed.
    private func separated(_ a: [Edge], _ b: [Edge]) -> Bool {
        a.contains { e in
            b.allSatisfy { ($0.a - e.a).side(of: e.direction) <= 0 }
        }
    }

    /// A vertex in the interior of an actual side forms a T-junction. Once
    /// collinearity holds, project along any transverse axis to check between-ness.
    private func hasPartialContact(_ a: [Edge], _ b: [Edge]) -> Bool {
        for e in a {
            for vertex in b where vertex.a != e.a && vertex.a != e.b {
                let delta = vertex.a - e.a
                if delta.side(of: e.direction) == 0,
                   delta.side(of: e.direction + 2) < 0,
                   (vertex.a - e.b).side(of: e.direction + 2) > 0 {
                    return true
                }
            }
        }
        return false
    }
}
