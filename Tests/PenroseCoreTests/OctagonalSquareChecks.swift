import Foundation
import PenroseCore

extension GeometryTests {
    func octagonalSquareChecks() throws {
        try squareChecks(.octSquare, order: 8, bars: 6)
        try squareChecks(.dodecSquare, order: 12, bars: 10)
    }

    private func squareChecks(_ kind: Kind, order: Int, bars: Int) throws {
        let quarter = order / 4
        expect(kind.orientationCount == order && kind.matchingOrientationCount == quarter)
        let reference = AmmannGrid([Tile(kind)]).segments[0]
        expect(reference.count == bars)
        let shift = Vertex(5, -2, 8, 1, order: order)
        var poses = Set<[Int]>()
        for step in 0..<order {
            let square = Tile(kind, at: shift, turn: step)
            let data = try JSONEncoder().encode(square)
            let copy = try JSONDecoder().decode(Tile.self, from: data)
            expect(copy == square && copy.turn == step)
            expect(Tile(kind, at: shift, turn: step - order) == copy)
            expect(Set(copy.edges) == Set(copy.matchingPose.edges))
            expect(copy.matchingPose.turn == step % quarter)

            // Independently rotate every endpoint in physical space.
            let angle = CGFloat(step) * 2 * .pi / CGFloat(order)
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
                    $0.normal == (bar.normal + step) % (order / 2) &&
                    ((near(a, $0.a) && near(b, $0.b)) || (near(a, $0.b) && near(b, $0.a)))
                })
            }
            // Quantized midpoint offsets identify the drawn pattern after
            // removing translation. The outline repeats each quarter turn.
            let center = copy.center
            let key = actual.map { bar in
                let x = Int(((bar.a.x + bar.b.x - 2 * center.x) * 1000).rounded())
                let y = Int(((bar.a.y + bar.b.y - 2 * center.y) * 1000).rounded())
                return x * 10000 + y
            }.sorted()
            expect(poses.insert(key).inserted)

            // Two Socolar squares cannot share a side. Attach a hexagon
            // instead, then snap a square back onto the shared side.
            let patch = Patch([copy])
            let neighbor: Kind = kind == .octSquare ? .octSquare : .hexagon
            for edge in copy.edges {
                let fits = patch.placements(on: edge, kind: neighbor, strict: true)
                expect(fits.count == 1)
                expect(patch.placements(on: edge, kind: neighbor, strict: false) == fits)
                let reverse = Patch(fits).placements(on: edge.reversed, kind: kind, strict: true)
                expect(reverse == [copy.matchingPose])
                let common = AmmannGrid([copy] + fits)
                expect(common.unresolvedCount == 0)
                expect(common.segments.map(\.count) == [bars, neighbor == .hexagon ? 15 : 6])
            }
        }
        let sample = OtherTilings.example(kind.family)
        let turned = sample.map { tile -> Tile in
            guard tile.kind == kind else { return tile }
            return Tile(kind, at: tile.vertices[1], turn: tile.turn + quarter)
        }
        expect(AmmannGrid(turned).unresolvedCount == 0)
        let expanded = try OtherTilings.inflate(turned)
        let original = try OtherTilings.inflate(sample)
        expect(Set(expanded) == Set(original))
    }
}
