import Foundation
import PenroseCore

extension GeometryTests {
    func fixedMarkingChecks() throws {
        for family in [Family.octagonal, .socolar] {
            let sample = OtherTilings.example(family)
            let inflated = try OtherTilings.inflate(AmmannGrid.preservingFit(sample))
            // Exercise initial registration on fresh geometry. Inflation
            // already carries its own marks, tested in InflationChecks.
            for patch in [sample, inflated.map(\.matchingPose)] {
                let fit = AmmannGrid(patch)
                let placed = AmmannGrid.preservingFit(patch)
                let fixed = AmmannGrid(placed: placed).decorations
                expect(fit.unresolvedCount == 0 && !patch.isEmpty)
                expect(placed.count == patch.count && fixed.count == patch.count)
                let data = try JSONEncoder().encode(placed)
                let restored = try JSONDecoder().decode([Tile].self, from: data)
                expect(restored == placed)
                expect(AmmannGrid(placed: restored).decorations == fixed)

                let shift = Vertex(37, -3, 5, 9, order: family.order)
                for i in patch.indices {
                    let tile = placed[i], projected = fit.decorations[i], piece = fixed[i]
                    // A different starting corner permutes the CCW edges.
                    // Match both arrow fields by physical edge, including its tail.
                    let edges = patch[i].edges, actual = tile.edges
                    expect(tile.kind == patch[i].kind && Set(actual) == Set(edges))
                    expect(projected.arrows.count == edges.count && piece.arrows.count == actual.count)
                    let byEdge = Dictionary(uniqueKeysWithValues: zip(edges, projected.arrows))
                    for (edge, mark) in zip(actual, piece.arrows) {
                        expect(byEdge[edge] == mark)
                    }
                    compareBars(projected.segments, piece.segments)

                    // Lift each tile away from all neighbors, then translate it.
                    // Its vertex keys can differ from a fresh single-tile fit.
                    expect(AmmannGrid(placed: [tile]).decorations == [piece])
                    let moved = AmmannGrid(placed: [tile.translated(by: shift)]).decorations[0]
                    expect(moved.arrows == piece.arrows)
                    compareBars(piece.segments, moved.segments, transform: { p in
                        CGPoint(x: p.x + shift.point.x, y: p.y + shift.point.y)
                    })
                    checkRegisteredRotation(tile, piece)
                }
            }

            // A straight strip exceeds either window. Cycle the starting
            // corner so replacing every square by its footprint would fail.
            let kind: Kind = family == .octagonal ? .octSquare : .dodecSquare
            let strip = (0..<4).map { i in
                let square = Tile(kind, at: Vertex(i, 0, 0, 0, order: family.order))
                return Tile(kind, at: square.vertices[i], turn: i * (family.order / 4))
            }
            expect(AmmannGrid(strip).unresolvedCount == strip.count)
            let saved = AmmannGrid.preservingFit(strip)
            let fixed = AmmannGrid(placed: saved).decorations
            expect(fixed.count == strip.count)
            for i in strip.indices {
                let local = AmmannGrid([strip[i]]).decorations[0]
                compareBars(local.segments, fixed[i].segments)
            }

            // Even a Defect contact must leave the chosen markings alone.
            let neighbor: Kind = family == .octagonal ? .octSquare : .hexagon
            let square = Tile(kind)
            let fits = Patch([square]).starFootprints(on: square.edges[0], kind: neighbor)
            expect(fits.count == 1)
            for i in square.vertices.indices {
                let pose = Tile(kind, at: square.vertices[i], turn: i * (family.order / 4))
                let pair = [pose, fits[0]]
                let separate = pair.map { AmmannGrid(placed: [$0]).decorations[0] }
                expect(AmmannGrid(placed: pair).decorations == separate)
            }
        }
    }

    // Rotate about a non-origin corner using exact lattice steps. Compare
    // the painted markings with a direct Euclidean rotation of the originals.
    private func checkRegisteredRotation(_ tile: Tile, _ original: AmmannGrid.Decoration) {
        let pivot = tile.vertices[1], center = pivot.point
        let order = tile.kind.family.order
        var current = tile
        for step in 1...order {
            let origin = pivot + (current.origin - pivot).rotated(by: 1)
            current = Tile(tile.kind, at: origin, turn: current.turn + 1).carryingMarkings(of: current)
            let painted = AmmannGrid(placed: [current]).decorations[0]
            let angle = 2 * CGFloat.pi * CGFloat(step) / CGFloat(order)
            let c = cos(angle), s = sin(angle)
            compareBars(original.segments, painted.segments, normal: { ($0 + step) % (order / 2) }) { p in
                let x = p.x - center.x, y = p.y - center.y
                return CGPoint(x: center.x + c*x - s*y, y: center.y + s*x + c*y)
            }
            // Edge signs follow CCW traversal. Vertex directions use half-steps.
            expect(painted.arrows.map(\.edgeSign) == original.arrows.map(\.edgeSign))
            expect(painted.arrows.map(\.vertexDirection) ==
                   original.arrows.map { ($0.vertexDirection + 2 * step) % (2 * order) })
        }
        expect(current == tile)
    }

    // Clipping and tile templates can enumerate and orient segments differently.
    // Consume each match once, comparing both endpoints and the unoriented axis.
    func compareBars(_ expected: [AmmannGrid.Segment], _ actual: [AmmannGrid.Segment],
                             normal: (Int) -> Int = { $0 }, transform: (CGPoint) -> CGPoint = { $0 }) {
        func near(_ p: CGPoint, _ q: CGPoint) -> Bool {
            hypot(p.x - q.x, p.y - q.y) < 1e-8
        }
        expect(!expected.isEmpty && expected.count == actual.count)
        var remaining = actual
        for bar in expected {
            let axis = normal(bar.normal), a = transform(bar.a), b = transform(bar.b)
            let match = remaining.firstIndex {
                axis == $0.normal && ((near(a, $0.a) && near(b, $0.b)) ||
                                      (near(a, $0.b) && near(b, $0.a)))
            }
            expect(match != nil)
            remaining.remove(at: match!)
        }
    }
}
