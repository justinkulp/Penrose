import Foundation

/// A decorated board uses actual cut polygons, including the separate
/// octagons/dodecagons. Nothing in this index depends on layer visibility.
struct BoylePatch: Sendable {
    let boundary: [Edge]
    let mismatchedEdges: [Edge]
    let mismatchedVertices: [Vertex]
    private let faces: [Face]
    private let open: [Edge: Seam]
    private let fans: [Vertex: Fan]

    init(_ tiles: [Tile]) {
        var open = [Edge: Seam]()
        var fans = [Vertex: Fan]()
        var bad = [Edge]()
        faces = tiles.map(Face.init)
        for face in faces {
            for (i, edge) in face.edges.enumerated() {
                let seam = face.pose.seams[i]
                if let back = open.removeValue(forKey: edge.reversed) {
                    if !seam.matches(back) { bad.append(edge.reversed) }
                } else {
                    open[edge] = seam
                }
                fans[edge.a, default: Fan()].add(face.pose.corners[i])
            }
        }
        self.open = open
        self.fans = fans
        boundary = faces.flatMap(\.edges).filter { open[$0] != nil }
        mismatchedEdges = bad
        mismatchedVertices = fans.compactMap { $1.broken(order: $0.order) ? $0 : nil }
    }

    func check(_ tile: Tile) -> Verdict {
        let candidate = Face(tile)
        if faces.contains(where: { $0.blocks(candidate) }) { return .blocked }
        var mismatch = false
        for (i, edge) in candidate.edges.enumerated() {
            if let back = open[edge.reversed] {
                let seam = candidate.pose.seams[i]
                // Chords always join one parent face to one vertex piece.
                if edge.direction % 2 == 1 && seam.isVertex == back.isVertex { return .blocked }
                if !seam.matches(back) { mismatch = true }
            }
            if var fan = fans[edge.a] {
                fan.add(candidate.pose.corners[i])
                if fan.broken(order: edge.a.order) { mismatch = true }
            }
        }
        return mismatch ? .mismatch : .legal
    }

    func placements(on edge: Edge, kind: Kind, strict: Bool) -> [Tile] {
        guard let exposed = open[edge], let poses = Pose.table[kind] else { return [] }
        let chord = edge.direction % 2 == 1
        let target = edge.reversed
        var accepted = [Tile](), defects = [Tile]()
        for (index, pose) in poses.enumerated() {
            if chord && exposed.isVertex == pose.seams[0].isVertex { continue }
            // A concave face can have several parallel cuts in one pose.
            for (i, side) in pose.edges.enumerated() where side.direction == target.direction {
                guard side.b - side.a == target.b - target.a,
                      !strict || exposed.matches(pose.seams[i]) else { continue }
                let tile = Tile(kind, at: target.a - side.a, turn: index % kind.orientationCount,
                                mirrored: index >= kind.orientationCount)
                switch check(tile) {
                case .legal: accepted.append(tile)
                case .mismatch: if !strict { defects.append(tile) }
                case .blocked: break
                }
            }
        }
        // A given directed target and turn determine the origin uniquely
        // for each side, and a simple polygon never repeats a side.
        return accepted + defects
    }
}

// The drawings are reconstructed from raster sheets. Use a small tolerance
// in parent-edge units for the measured markings only, never for incidence.
private let markingTolerance: CGFloat = 0.011

private struct Seam: Sendable {
    struct Crossing: Sendable {
        let axis: Int
        let offset: CGFloat
        let red: Bool
    }
    let isVertex: Bool
    var crossings = [Crossing]()

    func matches(_ other: Seam) -> Bool {
        crossings.count == other.crossings.count && crossings.allSatisfy { p in
            other.crossings.contains {
                p.axis == $0.axis && p.red == $0.red && abs(p.offset - $0.offset) <= markingTolerance
            }
        }
    }
}

/// Occupied angular sectors and outgoing colored rays, at π/n resolution.
/// Along-edge bars from two tiles coalesce. A missing continuation into
/// an unfilled sector is undecided, not a conflict.
private struct Fan: Sendable {
    var sectors = 0
    var red = 0
    var blue = 0

    mutating func add(_ other: Fan) {
        sectors |= other.sectors
        red |= other.red
        blue |= other.blue
    }

    func broken(order n: Int) -> Bool {
        let interior = sectors & ((sectors << 1) | (sectors >> (2*n - 1)))
        func interrupted(_ rays: Int) -> Bool {
            (((rays >> n) | (rays << n)) & interior & ~rays) != 0
        }
        return interrupted(red) || interrupted(blue)
    }
}

/// Precompute clipping and angular data once per oriented prototile, close
/// to the origin. Translation can never change its decoration.
private struct Pose: Sendable {
    static let table: [Kind: [Pose]] = {
        var result = [Kind: [Pose]]()
        for kind in Kind.allCases where kind.family.isBoyle {
            let sides = kind.canMirror ? [false, true] : [false]
            result[kind] = sides.flatMap { mirrored in
                (0..<kind.orientationCount).map { Pose(Tile(kind, turn: $0, mirrored: mirrored)) }
            }
        }
        return result
    }()

    let edges: [Edge]
    let seams: [Seam]
    let corners: [Fan]
    let ranges: [(axis: Int, low: Vertex, high: Vertex)]
    let parents: [(point: Vertex, mask: Int)]

    private init(_ tile: Tile) {
        let e = tile.edges, n = tile.kind.family.order
        let isVertex = tile.parentVertices.isEmpty
        var sides = Array(repeating: Seam(isVertex: isVertex), count: e.count)
        func sector(_ start: Int, _ end: Int) -> Int {
            let bits = ((1 << modulo(end - start, 2*n)) - 1) << start
            return (bits | (bits >> (2*n))) & ((1 << (2*n)) - 1)
        }
        var fans = e.indices.map { i -> Fan in
            let start = e[i].direction
            let end = e[(i + e.count - 1) % e.count].reversed.direction
            return Fan(sectors: sector(start, end))
        }
        func register(_ p: CGPoint, _ d: Int, _ red: Bool) {
            // Treat an endpoint at a corner as a directed ray rather than
            // arbitrarily assigning it to one of the two incident edges.
            var nearest = 0, distance = CGFloat.infinity
            for (i, edge) in e.enumerated() {
                let a = edge.a.point, b = edge.b.point
                let x = p.x-a.x, y = p.y-a.y
                if hypot(x, y) <= markingTolerance {
                    if red { fans[i].red |= 1 << d } else { fans[i].blue |= 1 << d }
                    return
                }
                let dx = b.x-a.x, dy = b.y-a.y
                let t = min(1, max(0, (x*dx + y*dy) / (dx*dx + dy*dy)))
                let delta = hypot(x - t*dx, y - t*dy)
                if delta < distance { nearest = i; distance = delta }
            }
            guard distance <= markingTolerance else { return }
            let a = e[nearest].a.point, b = e[nearest].b.point
            // Project relative to the side midpoint on the line's normal.
            // This is invariant when the adjacent tile reverses the side.
            let angle = CGFloat(d % n) * .pi / CGFloat(n)
            let q = (p.y - (a.y+b.y)/2)*cos(angle) - (p.x - (a.x+b.x)/2)*sin(angle)
            sides[nearest].crossings.append(.init(axis: d % n, offset: q, red: red))
        }
        for line in tile.boyleLines {
            let dx = line.b.x - line.a.x, dy = line.b.y - line.a.y
            guard hypot(dx, dy) > markingTolerance else { continue }
            let theta = atan2(dy, dx) * CGFloat(n) / .pi
            let direction = modulo(Int(theta.rounded()), 2*n)
            register(line.a, direction, line.isRed)
            register(line.b, (direction + n) % (2*n), line.isRed)
        }
        let vertices = e.map(\.a)
        ranges = [0, n/4].map { axis in
            let ordered = vertices.sorted { ($0 - $1).side(of: axis) < 0 }
            return (axis, ordered.first!, ordered.last!)
        }
        if isVertex {
            parents = [(tile.origin, 0)]
        } else {
            let sides = e.filter { $0.direction.isMultiple(of: 2) }
            parents = tile.parentVertices.enumerated().map { i, point in
                let previous = sides[(i + sides.count - 1) % sides.count]
                return (point, sector(sides[i].direction, previous.reversed.direction))
            }
        }
        edges = e
        seams = sides
        corners = fans
    }
}

/// The cut boundaries are concave. Test proper crossings, partial segment
/// contacts, overlapping angular sectors at a common corner, and finally
/// containment. All geometry decisions use the exact lattice.
private struct Face: Sendable {
    let pose: Pose
    let edges: [Edge]
    let origin: Vertex

    init(_ tile: Tile) {
        pose = Pose.table[tile.kind]![tile.poseIndex]
        origin = tile.origin
        edges = pose.edges.map {
            Edge(a: $0.a + tile.origin, b: $0.b + tile.origin, tag: 0,
                 direction: $0.direction, directionOrder: $0.directionOrder)
        }
    }

    func blocks(_ other: Face) -> Bool {
        let delta = other.origin - origin
        if delta.isDistant { return false }
        for (a, b) in zip(pose.ranges, other.pose.ranges) {
            if (delta + b.low - a.high).side(of: a.axis) > 0 ||
               (delta + b.high - a.low).side(of: a.axis) < 0 { return false }
        }

        // Most snapped pairs share a parent corner. The parents are convex,
        // with identical cuts, so the two angular sectors there determine
        // overlap exactly. A vertex piece fills the entire omitted polygon.
        for a in pose.parents {
            for b in other.pose.parents where a.point == b.point + delta {
                if a.mask == 0 || b.mask == 0 { return a.mask == b.mask }
                return a.mask & b.mask != 0
            }
        }

        var touching = false
        for (i, e) in edges.enumerated() {
            for (j, f) in other.edges.enumerated() {
                if e.a == f.a {
                    touching = true
                    if pose.corners[i].sectors & other.pose.corners[j].sectors != 0 { return true }
                }
                let a = (f.a - e.a).side(of: e), b = (f.b - e.a).side(of: e)
                if a == 0 && inside(f.a, segment: e) { return true }
                if a*b > 0 { continue }
                let c = (e.a - f.a).side(of: f), d = (e.b - f.a).side(of: f)
                if c == 0 && inside(e.a, segment: f) { return true }
                if a*b < 0 && c*d < 0 { return true }
            }
        }
        return !touching && (contains(other.edges[0].a) || other.contains(edges[0].a))
    }

    // Precondition: point and side are collinear.
    private func inside(_ p: Vertex, segment e: Edge) -> Bool {
        let normal = e.direction + e.directionOrder / 4
        return (p - e.a).side(of: normal, directionOrder: e.directionOrder) < 0 &&
               (p - e.b).side(of: normal, directionOrder: e.directionOrder) > 0
    }

    private func contains(_ p: Vertex) -> Bool {
        var inside = false
        for e in edges {
            let a = (e.a - p).side(of: 0), b = (e.b - p).side(of: 0)
            if (a > 0) != (b > 0), (p - e.a).side(of: e) == (b > 0 ? 1 : -1) {
                inside.toggle()
            }
        }
        return inside
    }
}
