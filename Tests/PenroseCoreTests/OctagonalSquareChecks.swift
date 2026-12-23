import Foundation
import PenroseCore

extension GeometryTests {
    func octagonalSquareChecks() throws {
        expect(Kind.octSquare.orientationCount == 8)
        let reference = AmmannGrid([Tile(.octSquare)]).segments[0]
        expect(reference.count == 6)
        let shift = Vertex(5, -2, 8, 1, order: 8)
        var poses = Set<[Int]>()
        for step in 0..<8 {
            let square = Tile(.octSquare, at: shift, turn: step)
            let data = try JSONEncoder().encode(square)
            let copy = try JSONDecoder().decode(Tile.self, from: data)
            expect(copy == square && copy.turn == step)
            expect(Tile(.octSquare, at: shift, turn: step - 8) == copy)
            expect(Set(copy.edges) == Set(copy.matchingPose.edges))
            expect(copy.matchingPose.turn == step % 2)

            // Independently rotate every endpoint in physical space.
            let angle = CGFloat(step) * .pi / 4
            func rotated(_ p: CGPoint) -> CGPoint {
                CGPoint(x: shift.point.x + p.x * cos(angle) - p.y * sin(angle),
                        y: shift.point.y + p.x * sin(angle) + p.y * cos(angle))
            }
            func near(_ a: CGPoint, _ b: CGPoint) -> Bool {
                hypot(a.x - b.x, a.y - b.y) < 1e-9
            }
            let actual = AmmannGrid([copy]).segments[0]
            expect(actual.count == reference.count)
            for bar in reference {
                let a = rotated(bar.a), b = rotated(bar.b)
                expect(actual.contains {
                    $0.normal == (bar.normal + step) % 4 &&
                    ((near(a, $0.a) && near(b, $0.b)) || (near(a, $0.b) && near(b, $0.a)))
                })
            }
            // Quantized midpoint offsets identify the drawn pattern after
            // removing translation. The outline alone has just two poses.
            let center = copy.center
            let key = actual.map { bar in
                let x = Int(((bar.a.x + bar.b.x - 2 * center.x) * 1000).rounded())
                let y = Int(((bar.a.y + bar.b.y - 2 * center.y) * 1000).rounded())
                return x * 10000 + y
            }.sorted()
            expect(poses.insert(key).inserted)

            // Shared A1 grids and local matching depend only on geometry.
            let patch = Patch([copy])
            for edge in copy.edges {
                let fits = patch.placements(on: edge, kind: .octSquare, strict: true)
                expect(fits.count == 1)
                expect(patch.placements(on: edge, kind: .octSquare, strict: false) == fits)
                let attached = [copy] + fits
                let common = AmmannGrid(attached)
                expect(common.unresolvedCount == 0)
                expect(common.segments.allSatisfy { $0.count == 6 })
            }
        }
        let sample = OtherTilings.example(.octagonal)
        let turned = sample.map { tile -> Tile in
            guard tile.kind == .octSquare else { return tile }
            return Tile(.octSquare, at: tile.vertices[1], turn: tile.turn + 2)
        }
        expect(AmmannGrid(turned).unresolvedCount == 0)
        let expanded = try OtherTilings.inflate(turned)
        let original = try OtherTilings.inflate(sample)
        expect(Set(expanded) == Set(original))
    }
}
