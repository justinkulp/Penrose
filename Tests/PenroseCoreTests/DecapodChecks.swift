import PenroseCore

extension GeometryTests {
    func decapodChecks() {
        for invalid in ["", "+-+-", "+++++++++?", "-----------"] {
            expect(Decapod.exterior(invalid).isEmpty)
            expect(Decapod.filling(invalid) == nil)
        }

        // Check nonintersection once per distinct pair. Only 130 exterior
        // tiles occur across the 1024 resolutions of the ten radial strips.
        var tested: [Tile: Set<Tile>] = [:]
        var filled = 0
        for mask in 0..<1024 {
            let signs = (0..<10).map { mask & (1 << $0) == 0 ? -1 : 1 }
            let word = signs.map { $0 > 0 ? "+" : "-" }.joined()
            let tiles = Decapod.exterior(word)
            expect(tiles.count == 70)
            for (i, tile) in tiles.enumerated() {
                let known = tested[tile] ?? []
                let unchecked = tiles.prefix(i).filter { !known.contains($0) }
                if !unchecked.isEmpty {
                    expect(Patch(unchecked).check(tile) == .legal)
                    tested[tile, default: []].formUnion(unchecked)
                }
            }

            // Cancel matched edges while building the tile adjacency graph.
            var rim: [Edge: Int] = [:]
            var neighbors = Array(repeating: [Int](), count: tiles.count)
            for (i, tile) in tiles.enumerated() {
                for e in tile.edges {
                    if let j = rim.removeValue(forKey: e.reversed) {
                        neighbors[i].append(j)
                        neighbors[j].append(i)
                    } else {
                        rim[e] = i
                    }
                }
            }
            var visited = Set([0]), stack = [0]
            while let i = stack.popLast() {
                for j in neighbors[i] where visited.insert(j).inserted { stack.append(j) }
            }
            expect(visited.count == tiles.count)
            expect(rim.count == 40)

            // Start at the lower left and walk in the ten unit directions.
            // The tile footprints traverse the inner boundary clockwise.
            var vertex = Vertex.unit(6) + Vertex.unit(8)
            for j in 0..<10 {
                let next = vertex + Vertex.unit(j)
                let edge = rim.keys.first { $0.a == next && $0.b == vertex }
                expect(edge?.tag == -signs[j])
                if let edge { rim.removeValue(forKey: edge) }
                vertex = next
            }
            let outer = Set(rim.keys)
            var chain = [Vertex: Vertex]()
            for edge in outer { chain[edge.a] = edge.b }
            expect(chain.count == 30)
            let start = outer.first!.a
            var cursor = start
            while let next = chain.removeValue(forKey: cursor) { cursor = next }
            expect(cursor == start && chain.isEmpty)

            if let inside = Decapod.filling(word) {
                filled += 1
                expect(inside.count == 10)
                var whole = tiles
                for tile in inside {
                    expect(Patch(whole).check(tile) == .legal)
                    whole.append(tile)
                }
                expect(Set(Patch(whole).boundary) == outer)
            }
        }
        expect(filled == 10)
    }
}
