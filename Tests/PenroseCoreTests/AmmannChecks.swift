import Foundation
import PenroseCore

extension GeometryTests {
    func ammannChecks() throws {
        // Register the phase against the acute corner in Figs. 11 and 28.
        // A translated grid could pass every spacing and continuity test.
        for (kind, offsets) in [(Kind.octRhomb, [sqrt(2.0)/4, 1 + sqrt(2.0)/4]),
                                (Kind.dodecRhomb, [sqrt(3.0)/2 - 0.25, 1.25])] {
            let grid = AmmannGrid([Tile(kind)])
            let x = grid.segments[0].filter { $0.normal == 0 }.map { Double($0.a.x) }.sorted()
            expect(x.count == offsets.count)
            for (a, b) in zip(x, offsets) { expect(abs(a-b) < 1e-9) }
        }
        for family in [Family.octagonal, .socolar] {
            for kind in Kind.allCases where kind.family == family {
                for turn in 0..<family.order {
                    let tile = Tile(kind, turn: turn)
                    checkGrid([tile], AmmannGrid([tile]).segments)
                }
            }

            let sample = OtherTilings.example(family)
            let expanded = try OtherTilings.inflate(AmmannGrid.preservingFit(sample))
            for patch in [sample, expanded] {
                let grid = AmmannGrid(patch)
                expect(grid.unresolvedCount == 0)
                checkGrid(patch, grid.segments)
            }

            // Widely separated copies have no common internal window. Each
            // must still have a consistent grid, independent of the other.
            let shift = Vertex(45, -6, 2, 1, order: family.order)
            let copy = sample.map { $0.translated(by: shift) }
            let both = AmmannGrid(sample + copy)
            expect(both.unresolvedCount == 0)
            checkGrid(sample, Array(both.segments.prefix(sample.count)))
            checkGrid(copy, Array(both.segments.dropFirst(sample.count)))

            // A long square strip cannot fit a single window. It should not
            // prevent a disconnected valid patch from receiving its bars.
            let square: Kind = family == .octagonal ? .octSquare : .dodecSquare
            let strip = (0..<8).map { Tile(square, at: Vertex(50+$0, 0, 0, 0, order: family.order)) }
            let partial = AmmannGrid(strip + sample)
            expect(partial.unresolvedCount == strip.count)
            checkGrid(sample, Array(partial.segments.dropFirst(strip.count)))
        }
    }

    /// Check the drawn fragments geometrically, independent of the cut phase
    /// or formula for indexing the parallel lines.
    func checkGrid(_ tiles: [Tile], _ fragments: [[AmmannGrid.Segment]]) {
        expect(!tiles.isEmpty && tiles.count == fragments.count)
        let oct = tiles[0].kind.family == .octagonal
        let directions = oct ? 4 : 6
        let tolerance: CGFloat = 1e-7
        var offsets = [[CGFloat]](repeating: [], count: directions)
        var seam = [Edge: [(Int, CGPoint)]]()

        for (tile, bars) in zip(tiles, fragments) {
            let edges = tile.edges
            expect(bars.count == (oct ? 6 : tile.kind == .hexagon ? 15 : 10))
            var ends = [[(Int, CGPoint)]](repeating: [], count: edges.count)
            for bar in bars {
                expect((0..<directions).contains(bar.normal))
                let angle = CGFloat(bar.normal) * .pi / CGFloat(directions)
                func projection(_ p: CGPoint) -> CGFloat { p.x * cos(angle) + p.y * sin(angle) }
                expect(abs(projection(bar.a) - projection(bar.b)) < tolerance)
                expect(hypot(bar.a.x - bar.b.x, bar.a.y - bar.b.y) > tolerance)
                offsets[bar.normal].append(projection(bar.a))
                for p in [bar.a, bar.b] {
                    let sides = edges.indices.filter { i in
                        let a = edges[i].a.point, b = edges[i].b.point
                        let x = p.x-a.x, y = p.y-a.y
                        let along = x * (b.x-a.x) + y * (b.y-a.y)
                        let across = x * (b.y-a.y) - y * (b.x-a.x)
                        return along > tolerance && along < 1-tolerance && abs(across) < tolerance
                    }
                    expect(sides.count == 1)
                    ends[sides[0]].append((bar.normal, p))
                }
            }
            for (edge, hits) in zip(edges, ends) {
                if var opposite = seam.removeValue(forKey: edge.reversed) {
                    for (normal, p) in hits {
                        let match = opposite.firstIndex { index, q in
                            normal == index && hypot(p.x-q.x, p.y-q.y) < tolerance
                        }
                        expect(match != nil)
                        opposite.remove(at: match!)
                    }
                    expect(opposite.isEmpty)
                } else {
                    seam[edge] = hits
                }
            }
        }
        expect(Set(seam.keys) == Set(Patch(tiles).boundary))

        // Every projected interval through a connected cluster appears.
        // Collapse repeated offsets at seams, then verify both spacings.
        let short = oct ? sqrt(CGFloat(0.5)) : (3 - sqrt(CGFloat(3))) / 2
        let long = oct ? CGFloat(1) : sqrt(CGFloat(3)) / 2
        for direction in offsets {
            let sorted = direction.sorted()
            var small = false, large = false
            for (a,b) in zip(sorted, sorted.dropFirst()) where b-a > tolerance {
                if abs(b-a-short) < tolerance { small = true }
                else if abs(b-a-long) < tolerance { large = true }
                else { expect(false, test: "Unexpected grid interval \(b-a)") }
            }
            if tiles.count > 1 { expect(small && large) }
        }
    }
}
