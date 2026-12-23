import PenroseCore

extension GeometryTests {
    func decapodChecks() {
        for invalid in ["", "+-+-", "+++++++++?", "-----------"] {
            expect(Decapod.exterior(invalid).isEmpty)
            expect(Decapod.exterior(invalid, wormLength: 7).isEmpty)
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

        let batman = "++-++--+--"
        expect(Decapod.wormLengths == 2...10_000)
        for length in [Int.min, 0, 1, 10_001, Int.max] {
            expect(Decapod.exterior(batman, wormLength: length).isEmpty)
        }
        expect(Decapod.exterior(batman, wormLength: 2) == Decapod.exterior(batman))
        expect(Decapod.exterior(batman, wormLength: 10_000).count == 300_010)
        checkWorms("++++++++++", length: 3)
        checkWorms("----------", length: 13)
        checkWorms(batman, length: 89)
    }

    private func checkWorms(_ word: String, length: Int) {
        let collar = Decapod.exterior(word)
        let tiles = Decapod.exterior(word, wormLength: length)
        expect(tiles.starts(with: collar) && tiles.count == 70 + 30 * (length - 2))
        let patch = Patch(tiles)
        expect(patch.mismatchedEdges.isEmpty && patch.boundary.count == 40 * (length - 1))
        let holes = HoleSolver.holes(in: tiles)
        expect(holes.count == 1 && holes.first?.edges == HoleSolver.holes(in: collar).first?.edges)
        if length == 3 {
            for (i, tile) in tiles.enumerated() where i >= collar.count {
                expect(Patch(Array(tiles.prefix(i))).check(tile) == .legal)
            }
        }
        if let inside = Decapod.filling(word) {
            expect(Patch(tiles + inside).mismatchedEdges.isEmpty)
            expect(HoleSolver.holes(in: tiles + inside).isEmpty)
        }

        // Index directed edges so every hexagon can be recovered from its
        // six exterior sides in constant time, independent of tile order.
        struct Side: Hashable { let a, b: Vertex }
        var owner = [Side: (tile: Tile, tag: Int)]()
        for tile in tiles {
            for e in tile.edges {
                let side = Side(a: e.a, b: e.b)
                expect(owner.updateValue((tile, e.tag), forKey: side) == nil)
            }
        }

        var added = Set<Tile>()
        var start = Vertex.unit(6) + Vertex.unit(8)
        for (j, sign) in word.enumerated() {
            let arrow = sign == "+" ? 1 : -1
            var a = start, b = start + Vertex.unit(j)
            start = b
            // Merge crossing times p/sin(72°) and q/sin(36°).
            // p < φq iff p² < pq + q². The first two cells are in the collar.
            var p = 1, q = 1
            for step in 1...length {
                let long = p*p < p*q + q*q
                if long { p += 1 } else { q += 1 }
                let m = long ? 2 : 1
                let left = Vertex.unit(j + 5 + m), right = Vertex.unit(j - m)
                let nextA = a + left + right, nextB = b + left + right
                let loop = [b, a, a + left, nextA, nextB, b + right, b]
                let sides = zip(loop, loop.dropFirst()).compactMap { x, y in owner[Side(a: x, b: y)] }
                expect(sides.count == 6, test: "Worm \(j), hexagon \(step)")
                expect(sides[0].tag == -arrow && sides[3].tag == arrow)
                let cell = Set(sides.map { $0.tile })
                expect(cell.count == 3 && cell.filter { $0.kind == .thick }.count == (long ? 2 : 1))
                // Six unpaired sides leave three internal joins. Each cell
                // shares its incoming edge with the preceding one on the ray.
                expect(Patch(Array(cell)).boundary.count == 6)
                if step > 2 { added.formUnion(cell) }
                a = nextA
                b = nextB
            }
        }
        expect(added == Set(tiles.dropFirst(70)))
    }
}
