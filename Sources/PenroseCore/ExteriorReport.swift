import Foundation

/// Geometry of protected, empty unit decagons on a P3 board.
public struct ExteriorReport: Sendable {
    public struct Chord: Sendable {
        /// From an unmatched mark to its projected exit on the opposite side.
        public let a, b: CGPoint
    }

    public let cores: [Hole]
    public let interruptions: [Chord]
    /// Clockwise, as encountered on Patch.boundary.
    public let rim: Set<Edge>
    public internal(set) var collisions: Set<Tile> = []
    public internal(set) var collisionEdges: Set<Edge> = []

    init(patch: Patch) {
        let holes = HoleSolver.holes(in: patch, family: .rhombs).filter { hole in
            let edges = hole.edges
            return edges.count == 10 && edges.indices.allSatisfy { i in
                let e = edges[i]
                return abs(e.tag) == 1 && e.direction == mod10(edges[0].direction + i)
                    && e.b - e.a == Vertex.unit(e.direction)
            }
        }
        cores = Self.emptyCores(holes, in: patch)
        interruptions = cores.flatMap(Self.interruptedChords)
        rim = Set(cores.flatMap { $0.edges.map(\.reversed) })
    }

    // A detached island inside a simple convex rim has an exposed vertex
    // strictly inside. Index the rims so we only scan the boundary once.
    private static func emptyCores(_ holes: [Hole], in patch: Patch) -> [Hole] {
        guard !holes.isEmpty else { return [] }
        func cell(_ vertex: Vertex) -> SIMD2<Int> {
            let p = vertex.point
            return SIMD2(Int(floor(p.x / 4)), Int(floor(p.y / 4)))
        }
        var nearby = [SIMD2<Int>: [Int]]()
        for i in holes.indices {
            // The diameter is 2φ < 4, so all points lie within one cell
            // of the first corner. The actual inclusion test is exact.
            let key = cell(holes[i].edges[0].a)
            for x in -1...1 {
                for y in -1...1 {
                    nearby[key &+ SIMD2(x, y), default: []].append(i)
                }
            }
        }
        var occupied = Set<Int>()
        for e in patch.boundary {
            guard let candidates = nearby[cell(e.a)] else { continue }
            for i in candidates where !occupied.contains(i) {
                if holes[i].edges.allSatisfy({ (e.a - $0.a).side(of: $0.direction) > 0 }) {
                    occupied.insert(i)
                }
            }
        }
        return holes.indices.compactMap { occupied.contains($0) ? nil : holes[$0] }
    }

    private static func interruptedChords(_ core: Hole) -> [Chord] {
        let edges = core.edges
        let anchor = edges[0].a
        let origin = anchor.point
        // For each normal, the two pairs of oblique midpoint marks always
        // match by reflection. The perpendicular mark at fraction t reaches
        // the opposite side at 1−t in CCW order. Equal signs therefore give
        // two distinct offsets, one from each side. Opposite signs match.
        return edges.indices.compactMap { i in
            let e = edges[i], opposite = edges[(i + 5) % 10]
            guard e.tag == opposite.tag else { return nil }
            let d = (e.b - e.a).point
            let t = CGFloat(e.tag) * PenroseBars.singleArrowFraction
            func endpoint(_ vertex: Vertex) -> CGPoint {
                let p = (vertex - anchor).point
                return CGPoint(x: origin.x + (p.x + t * d.x), y: origin.y + (p.y + t * d.y))
            }
            return Chord(a: endpoint(e.tag > 0 ? e.a : e.b),
                         b: endpoint(e.tag > 0 ? opposite.b : opposite.a))
        }
    }
}
