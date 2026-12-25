import PenroseCore

extension GeometryTests {
    func socolarGlyphChecks() throws {
        // Socolar (1989), Figs. 1(c) and 5(b,c). Both hands are drawn in
        // Steurer & Deloudi, Fig. 1.20. Orient each as in Socolar, starting
        // with the eastward bottom edge. The two hands share a tail ray
        // but have different head rays, measured CCW in 15° steps from +x.
        // Printed edge arrows run opposite to internal edgeSign.
        // Each 30° sector has equal (0), increasing (+) or decreasing (-) radii.
        let motifs: [Kind: (signs: [Int], fragments: [[String]], tail: Int, heads: [Int])] = [
            .dodecSquare: ([1,-1,-1,1], [
                ["0+0", "0-0", "0-0", "0+0"],
                ["0+0", "0+0", "0-0", "0-0"]
            ], 9, [18,0]),
            .dodecRhomb: ([-1,1,-1,1], [
                ["+", "-0+0+", "-", "-0-0+"],
                ["-", "-0+0+", "+", "-0-0+"]
            ], 13, [0,2]),
            .hexagon: ([1,-1,-1,-1,1,1], [
                ["0+0+", "-0-0", "0+0+", "-0-0", "0+0+", "-0-0"],
                ["-0-0", "0+0+", "-0-0", "0+0+", "-0-0", "0+0+"]
            ], 8, [18,22])
        ]
        let word = Array("0-0+0+0+0-0-")
        var seen = Set<[String]>()
        var seeds = [Kind: Tile]()
        func check(_ tiles: [Tile], plate: [Vertex: [Int]]? = nil) -> [Vertex: Int] {
            var keys = [Vertex: Int]()
            var remaining = plate ?? [:]
            for (tile, piece) in zip(tiles, AmmannGrid(placed: tiles).decorations) {
                let edges = tile.edges, n = edges.count
                let marks = piece.arrows, motif = motifs[tile.kind]!
                expect(marks.count == n)
                var fragments = [String]()
                for (i, edge) in edges.enumerated() {
                    guard let key = marks[i].socolarKey, (0..<12).contains(key) else {
                        expect(false, test: "Missing or invalid Socolar key")
                        return [:]
                    }
                    if let previous = keys.updateValue(key, forKey: edge.a) {
                        expect(previous == key, test: "Incident tiles share the complete key")
                    }
                    let end = edges[(i+n-1) % n].reversed.direction
                    let span = (end - edge.direction + 12) % 12
                    let first = edge.direction - key + 12
                    fragments.append(String((0..<span).map { word[(first+$0) % 12] }))
                }
                // A different starting corner may cyclically permute both words.
                let matches = edges.indices.contains { start in
                    let order = edges.indices.map { ($0 + start) % n }
                    guard order.map({ -marks[$0].edgeSign }) == motif.signs else { return false }
                    let sectors = order.map { fragments[$0] }
                    guard let hand = motif.fragments.firstIndex(of: sectors) else { return false }
                    seen.insert(sectors)
                    let edge = edges[start], turn = edge.direction
                    if hand == 0 && seeds[tile.kind] == nil {
                        let origin = (tile.origin - edge.a).rotated(by: -turn)
                        seeds[tile.kind] = Tile(tile.kind, at: origin, turn: tile.turn - turn)
                            .carryingMarkings(of: tile)
                    }
                    if plate != nil {
                        let center2 = edge.a + edges[(start+n/2) % n].a
                        let arms = [motif.tail, motif.heads[hand]].map { ($0 + 2*turn) % 24 }
                        expect(remaining.removeValue(forKey: center2) == arms,
                               test: "Fig. 1(c) child at twice-center \(center2.coefficients)")
                    }
                    return true
                }
                expect(matches, test: "Published Socolar sectors and arrows on \(tile.kind)")
            }
            expect(remaining.isEmpty, test: "Every child in Fig. 1(c) is present")
            return keys
        }

        let sample = AmmannGrid.preservingFit(OtherTilings.example(.socolar))
        let parents = check(sample)
        let children = check(try OtherTilings.inflate(sample))
        expect(seen.count == 6, test: "Exercise both hands of each Socolar prototile")

        // Socolar Fig. 1(c), cross-checked using Koga (2021), Fig. 2.
        // Walk the drawn unit edges from the lower-left parent dot to two
        // opposite child corners and add them. Store the four coefficients
        // of twice the center, then the two rays of the drawn bent arrow.
        // Their separation identifies the shape (9 square, 10 hexagon,
        // 11 rhomb) and the ordered pair fixes its orientation and hand.
        // Koga's extra exterior-centered squares are absent in Socolar.
        let plates: [Kind: [(Int,Int,Int,Int,Int,Int)]] = [
            .dodecSquare: [
                (0,2,4,2, 8,22), (-1,1,3,3, 9,20), (2,3,3,2, 3,16), (0,0,2,2, 10,20),
                (1,2,2,1, 9,18), (2,4,2,0, 2,16), (0,1,1,0, 15,2), (3,3,1,-1, 21,10),
                (2,2,0,0, 16,2)
            ],
            .dodecRhomb: [
                (4,6,2,0, 16,2), (3,5,1,0, 23,14), (6,7,1,-1, 13,22), (0,2,2,0, 22,12),
                (1,4,2,-1, 15,0), (5,5,0,0, 13,0), (3,4,1,-1, 7,20), (1,3,2,-2, 1,14),
                (5,4,0,-1, 3,12), (6,6,0,-2, 10,0), (0,1,1,-1, 1,16), (3,3,1,-2, 11,2),
                (2,2,0,-2, 4,14)
            ],
            .hexagon: [
                (-2,2,8,6, 16,2), (-3,1,7,6, 23,14), (0,3,7,5, 13,22), (-1,1,6,6, 13,0),
                (-3,0,7,5, 7,18), (0,4,7,3, 5,18), (-1,0,6,5, 3,12), (0,2,6,4, 10,0),
                (-4,0,6,4, 8,18), (2,4,6,2, 4,18), (-1,1,6,3, 11,0), (-2,1,5,3, 1,10),
                (1,3,5,2, 11,2), (-3,-1,4,4, 13,2), (3,5,4,1, 23,10), (0,2,4,2, 8,22),
                (-1,-1,3,4, 17,8), (-1,1,3,3, 9,20), (2,3,3,2, 3,16), (2,5,3,1, 19,4),
                (-3,-2,4,3, 21,6), (3,6,4,-1, 15,6), (-1,-2,3,3, 7,20), (2,6,3,-1, 5,16),
                (0,0,2,2, 10,20), (1,2,2,1, 9,18), (2,4,2,0, 2,16), (-2,-2,2,2, 4,18),
                (4,6,2,-2, 8,18), (0,-1,1,1, 7,22), (0,1,1,0, 15,2), (3,3,1,-1, 21,10),
                (3,5,1,-2, 5,14), (2,2,0,0, 16,2)
            ]
        ]
        for (kind, rows) in plates {
            guard let seed = seeds[kind] else {
                expect(false, test: "Missing Fig. 1(c) parent \(kind)")
                return
            }
            let plate = Dictionary(uniqueKeysWithValues: rows.map { a,b,c,d,tail,head in
                (Vertex(a,b,c,d,order: 12), [tail,head])
            })
            _ = check(try OtherTilings.inflate([seed]), plate: plate)
        }

        // Multiplication by 2 + ζ + ζ⁻¹ exchanges the two extremal dual
        // tips and reverses both rays. The complete key keeps its orientation.
        for (v, key) in parents {
            let scaled = v + v + v.rotated(by: 1) + v.rotated(by: -1)
            expect(children[scaled] == key, test: "Inflation preserves the inherited key")
        }
        let turned = sample.map {
            Tile($0.kind, at: $0.origin.rotated(by: 1), turn: $0.turn + 1).carryingMarkings(of: $0)
        }
        let rotated = check(turned)
        let expanded = check(try OtherTilings.inflate(turned))
        for (source, target) in [(parents, rotated), (children, expanded)] {
            expect(source.count == target.count)
            for (v, key) in source {
                expect(target[v.rotated(by: 1)] == (key + 1) % 12,
                       test: "A 30° rotation carries every Socolar key one step")
            }
        }
    }
}
