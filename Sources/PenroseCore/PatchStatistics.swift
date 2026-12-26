import Foundation

/// For an edge-to-edge, non-overlapping patch. The patch and tiles must
/// describe the same board. Line visibility and camera scale are irrelevant.
public struct PatchStatistics: Sendable {
    public let counts: [Kind: Int]
    public let exposedEdges, edgeDefects, vertexDefects, holes: Int
    public let area: Double
    public let components: Int

    public init(_ tiles: [Tile], patch: Patch) {
        exposedEdges = patch.boundary.count
        edgeDefects = patch.mismatchedEdges.count
        vertexDefects = patch.mismatchedVertices.count

        var counts = [Kind: Int]()
        var owner = [Vertex: Int]()
        var components = Components(tiles.count)
        var sides = 0
        for (i, tile) in tiles.enumerated() {
            counts[tile.kind, default: 0] += 1
            let vertices = tile.vertices
            sides += vertices.count
            for vertex in vertices {
                if let other = owner[vertex] {
                    components.join(i, other)
                } else {
                    owner[vertex] = i
                }
            }
        }
        // V − E + (tiles + holes) = components, including point contacts.
        // Each shared edge contributes two sides and each boundary edge one.
        let edges = (sides + exposedEdges) / 2
        holes = edges - owner.count + components.count - tiles.count
        self.components = components.count
        self.counts = counts

        // Measure each prototile once, in its own frame. C4/F4 use the
        // actual cut outline, including the separate vertex pieces.
        area = Kind.allCases.reduce(0.0) { sum, kind in
            guard let n = counts[kind] else { return sum }
            let twiceArea = Tile(kind).edges.reduce(0.0) { subtotal, edge in
                let p = edge.a.point, q = edge.b.point
                return subtotal + Double(p.x * q.y - p.y * q.x)
            }
            return sum + Double(n) * abs(twiceArea) / 2
        }
    }

    private struct Components {
        var count: Int
        private var parent: [Int]
        init(_ n: Int) {
            count = n
            parent = Array(0..<n)
        }

        private mutating func root(_ i: Int) -> Int {
            var x = i
            while parent[x] != x {
                parent[x] = parent[parent[x]]
                x = parent[x]
            }
            return x
        }

        mutating func join(_ a: Int, _ b: Int) {
            let x = root(a), y = root(b)
            if x != y {
                parent[x] = y
                count -= 1
            }
        }
    }
}
