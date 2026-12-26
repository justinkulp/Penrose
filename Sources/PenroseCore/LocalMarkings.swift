import Foundation

/// The marked local alphabet for all placements. The caller
/// checks geometry and vertex stars. Here even a point contact constrains
/// the complete key, including the part outside the drawn wedge.
struct LocalMarkings: Sendable {
    private struct Crossing: Sendable {
        let normal: Int
        let offset: CGFloat
    }

    private struct Mark: Sendable {
        let arrow: OriginalArrow
        let bars: [Crossing]

        func sharesKey(with other: OriginalArrow) -> Bool {
            arrow.sharesVertexKey(with: other)
        }

        func joins(_ other: Mark) -> Bool {
            guard arrow.edgeSign == -other.arrow.edgeSign, bars.count == other.bars.count else { return false }
            return zip(bars, other.bars).allSatisfy {
                $0.normal == $1.normal && abs($0.offset - $1.offset) < 1e-12
            }
        }
    }

    /// Measure both sides from the same end of the unit edge. Work in a
    /// small tile-local frame, before any conversion to world coordinates.
    private static func marks(_ tile: Tile) -> [Mark] {
        let art = AmmannGrid(placed: [tile]).decorations[0]
        return zip(tile.edges, art.arrows).map { edge, arrow in
            let side = edge.direction < edge.directionOrder / 2 ? edge : edge.reversed
            let p = side.a.point, u = (side.b - side.a).point
            var bars = [Crossing]()
            for bar in art.segments {
                for end in [bar.a, bar.b] {
                    let x = end.x - p.x, y = end.y - p.y
                    guard abs(x*u.y - y*u.x) < 1e-12 else { continue }
                    let offset = x*u.x + y*u.y
                    if offset > 0 && offset < 1 {
                        bars.append(Crossing(normal: bar.normal, offset: offset))
                    }
                }
            }
            bars.sort { $0.normal == $1.normal ? $0.offset < $1.offset : $0.normal < $1.normal }
            return Mark(arrow: arrow, bars: bars)
        }
    }

    private struct Pattern: Sendable {
        let tile: Tile
        let marks: [Mark] // In the canonical footprint's edge order.
    }

    /// Include the complete refinements of all six printed Socolar faces.
    /// Restore every symmetry of the footprint once. Neither dictionary
    /// iteration order nor the numbering of the input corners chooses a fit.
    private static let catalog: [Kind: [[Pattern]]] = {
        let motifs = OctagonalSubstitution.motifs + SocolarSubstitution.motifs + SocolarSubstitution.additionalMotifs
        var result = [Kind: [[Pattern]]]()
        for (kind, rows) in Dictionary(grouping: motifs, by: \.kind) {
            let period = kind.matchingOrientationCount
            let sorted = rows.sorted {
                if let a = $0.socolar, let b = $1.socolar {
                    if a.glyph != b.glyph { return a.glyph.rawValue < b.glyph.rawValue }
                    return a.keys.lexicographicallyPrecedes(b.keys)
                }
                guard let a = $0.a1, let b = $1.a1 else { return $0.a1 != nil }
                return (a.x, a.y, a.m, a.n) < (b.x, b.y, b.m, b.n)
            }
            result[kind] = (0..<period).map { angle in
                let ring = Tile(kind, turn: angle).edges
                var patterns = [Pattern]()
                for turn in stride(from: angle, to: kind.orientationCount, by: period) {
                    let pose = Tile(kind, turn: turn)
                    let aligned = pose.translated(by: .zero - pose.matchingPose.origin)
                    let edges = aligned.edges
                    let indices = ring.map { edges.firstIndex(of: $0)! }
                    for row in sorted {
                        let tile = aligned.carryingMarkings(of: row)
                        let marks = Self.marks(tile)
                        patterns.append(Pattern(tile: tile, marks: indices.map { marks[$0] }))
                    }
                }
                return patterns
            }
        }
        return result
    }()

    private var keys = [Vertex: OriginalArrow]()
    private(set) var broken = Set<Vertex>()
    private(set) var brokenEdges = [Edge]()
    private var boundary = [Edge: Mark]()

    init(_ tiles: [Tile]) {
        // A pre-existing defect cannot select a winning key by input order.
        // Only proposals touching that vertex are affected.
        var cache = [Tile: [Mark]]()
        for tile in tiles where tile.kind.family.hasA1Markings {
            let local = Tile(tile.kind, turn: tile.turn).carryingMarkings(of: tile)
            let marks = cache[local] ?? Self.marks(local)
            cache[local] = marks
            record(tile.edges, marks)
        }
    }

    private mutating func record(_ edges: [Edge], _ marks: [Mark]) {
        for (edge, mark) in zip(edges, marks) {
            if let key = keys[edge.a], !mark.sharesKey(with: key) { broken.insert(edge.a) }
            keys[edge.a] = mark.arrow
            if let other = boundary.removeValue(forKey: edge.reversed) {
                if !mark.joins(other) { brokenEdges.append(edge.reversed) }
            } else {
                boundary[edge] = mark
            }
        }
    }

    func candidates(for footprint: Tile) -> [Tile] {
        let face = footprint.matchingPose
        guard let poses = Self.catalog[face.kind] else { return [] }
        var options = poses[face.turn]
        for (i, edge) in face.edges.enumerated() {
            if broken.contains(edge.a) { return [] }
            if let key = keys[edge.a] { options.removeAll { !$0.marks[i].sharesKey(with: key) } }
            if let neighbor = boundary[edge.reversed] { options.removeAll { !$0.marks[i].joins(neighbor) } }
            if options.isEmpty { return [] }
        }
        return options.map { $0.tile.translated(by: face.origin) }
    }

    /// Read the actual held pose. A different registration with the same
    /// footprint cannot make a rigid drop legal.
    func accepts(_ tile: Tile, edges: [Edge]) -> Bool {
        let local = Tile(tile.kind, turn: tile.turn).carryingMarkings(of: tile)
        return accepts(edges, Self.marks(local))
    }

    private func accepts(_ edges: [Edge], _ marks: [Mark]) -> Bool {
        guard edges.count == marks.count else { return false }
        for (edge, mark) in zip(edges, marks) {
            if broken.contains(edge.a) { return false }
            if let key = keys[edge.a], !mark.sharesKey(with: key) { return false }
            if let neighbor = boundary[edge.reversed], !mark.joins(neighbor) { return false }
        }
        return true
    }
}
