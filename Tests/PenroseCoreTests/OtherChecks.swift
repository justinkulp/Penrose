import Foundation
import PenroseCore

extension GeometryTests {
    func otherChecks() throws {
        for family in Family.allCases where !family.isPenrose {
            if family.isBoyle {
                try boyleChecks(family)
                continue
            }
            let n = family.order
            let zero = Vertex.zero(order: n)
            let kinds = Kind.allCases.filter { $0.family == family }
            let sample = AmmannGrid.preservingFit(OtherTilings.example(family))
            expect(Set(sample.map(\.kind)) == Set(kinds), test: "Representative patch \(family)")
            expect(Patch(sample).mismatchedVertices.isEmpty, test: "Sample stars \(family)")
            let expanded = try TilingTransform.inflate.apply(to: sample)
            let lambda = n == 8 ? 1 + sqrt(2.0) : 2 + sqrt(3.0)
            expect(expanded.count > sample.count && expanded.count == Set(expanded).count)
            let points = Set(expanded.flatMap(\.vertices))
            for v in Set(sample.flatMap(\.vertices)) {
                expect(points.contains { hypot($0.point.x - lambda * v.point.x, $0.point.y - lambda * v.point.y) < 1e-8 },
                       test: "Scaled vertex \(family)")
            }
            expect(Patch(expanded).mismatchedVertices.isEmpty)
            let gaps = HoleSolver.holes(in: expanded)
            if family == .socolar {
                // Six exterior one-rhomb notches enclosed by Fig. 1(c).
                // Every center lies outside the scaled parent polygons.
                expect(gaps.count == 6)
                for gap in gaps {
                    expect(gap.edges.count == 4)
                    expect(sample.allSatisfy { parent in
                        parent.edges.contains { e in
                            let a = e.a.point, b = e.b.point, c = gap.center
                            return (b.x-a.x)*(c.y-lambda*a.y) < (b.y-a.y)*(c.x-lambda*a.x)
                        }
                    })
                }
            } else {
                expect(gaps.isEmpty, test: "Continuous inflation \(family)")
            }
            for k in -n...n {
                let e = Vertex.unit(k, order: n)
                let angle = Double(k) * 2 * .pi / Double(n)
                expect(hypot(e.point.x - cos(angle), e.point.y - sin(angle)) < 1e-12)
                expect(e + .unit(k + n/2, order: n) == zero)
            }
            for kind in kinds {
                let shift = Vertex.near(CGPoint(x: 1.21, y: -3.456), order: n)
                expect(hypot(shift.point.x - 1.21, shift.point.y + 3.456) < 0.003)
                for turn in 0..<n {
                    let shape = Tile(kind, at: shift, turn: turn)
                    let patch = Patch([shape])
                    expect(shape.vertices.contains(shift))
                    expect(shape.edges.last?.b == shape.origin)
                    expect(patch.check(shape) == .blocked)
                    let copy = try JSONDecoder().decode(Tile.self, from: JSONEncoder().encode(shape))
                    expect(shape == copy)
                    for side in shape.edges {
                        expect(side == side.reversed.reversed)
                        let loose = kinds.flatMap { patch.placements(on: side, kind: $0, strict: false) }
                        let strict = kinds.flatMap { patch.placements(on: side, kind: $0, strict: true) }
                        expect(!strict.isEmpty)
                        expect(Set(loose).count == loose.count)
                        let legal = loose.filter { patch.check($0) == .legal }
                        if family.hasA1Markings {
                            expect(legal.count == strict.count)
                            for tile in strict {
                                expect(patch.check(tile) == .legal)
                                expect(legal.filter { AmmannGrid.sameMarkedTile($0, tile) }.count == 1)
                            }
                        } else {
                            expect(Set(strict) == Set(legal))
                        }
                        for fit in loose {
                            expect(fit.edges.contains(side.reversed))
                            expect(Patch([fit]).check(shape) == patch.check(fit))
                        }
                    }
                }
            }
            // No allowed star contains three consecutive squares.
            let corners = (0..<3).map { Tile(kinds[0], turn: $0 * n / 4) }
            expect(Patch(Array(corners.prefix(2))).check(corners[2]) == .mismatch)
            expect(Patch(corners).mismatchedVertices.contains(zero))
            expect((try? TilingTransform.inflate.apply(to: corners)) == nil)
        }
    }
}
