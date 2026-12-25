import Foundation
import PenroseCore

extension GeometryTests {
    func ammannRotationChecks() throws {
        try rotationChecks(.octSquare, order: 8, period: 2, bars: 6, neighbor: .octSquare)
        try rotationChecks(.octRhomb, order: 8, period: 4, bars: 6, neighbor: .octSquare)
        try rotationChecks(.dodecSquare, order: 12, period: 3, bars: 10, neighbor: .hexagon)
        try rotationChecks(.dodecRhomb, order: 12, period: 6, bars: 10, neighbor: .dodecSquare)
        try rotationChecks(.hexagon, order: 12, period: 2, bars: 15, neighbor: .dodecSquare)
    }

    private func rotationChecks(_ kind: Kind, order: Int, period: Int, bars: Int, neighbor: Kind) throws {
        expect(kind.orientationCount == order && kind.matchingOrientationCount == period)
        let isRhomb = kind == .octRhomb || kind == .dodecRhomb
        let reference = AmmannGrid([Tile(kind)]).decorations[0]
        expect(reference.segments.count == bars)
        expect(reference.arrows.count == (kind == .hexagon ? 6 : 4))
        let shift = Vertex(5, -2, 8, 1, order: order)
        var poses = Set<[Int]>()
        for step in 0..<order {
            let tile = Tile(kind, at: shift, turn: step)
            let data = try JSONEncoder().encode(tile)
            let copy = try JSONDecoder().decode(Tile.self, from: data)
            expect(copy == tile && copy.turn == step)
            expect(Tile(kind, at: shift, turn: step - order) == copy)
            expect(Set(copy.edges) == Set(copy.matchingPose.edges))
            expect(copy.matchingPose.turn == step % period)

            // Independently rotate every endpoint in physical space.
            let angle = CGFloat(step) * 2 * .pi / CGFloat(order)
            func rotated(_ p: CGPoint) -> CGPoint {
                CGPoint(x: shift.point.x + p.x * cos(angle) - p.y * sin(angle),
                        y: shift.point.y + p.x * sin(angle) + p.y * cos(angle))
            }
            func near(_ a: CGPoint, _ b: CGPoint) -> Bool {
                hypot(a.x - b.x, a.y - b.y) < 1e-9
            }
            let piece = AmmannGrid([copy]).decorations[0]
            expect(piece.arrows.map(\.edgeSign) == reference.arrows.map(\.edgeSign))
            expect(piece.arrows.map(\.vertexDirection) ==
                   reference.arrows.map { ($0.vertexDirection + 2 * step) % (2 * order) })
            let actual = piece.segments
            expect(actual.count == bars)
            for bar in reference.segments {
                let a = rotated(bar.a), b = rotated(bar.b)
                expect(actual.contains {
                    $0.normal == (bar.normal + step) % (order / 2) &&
                    ((near(a, $0.a) && near(b, $0.b)) || (near(a, $0.b) && near(b, $0.a)))
                })
            }
            // Quantized midpoint offsets identify the drawn pattern after
            // removing translation. Rhomb bars repeat after half a turn,
            // but the vertex arrows at the same physical corners can change.
            let center = copy.center
            let key = actual.map { bar in
                let x = Int(((bar.a.x + bar.b.x - 2 * center.x) * 1000).rounded())
                let y = Int(((bar.a.y + bar.b.y - 2 * center.y) * 1000).rounded())
                return x * 10000 + y
            }.sorted()
            if isRhomb && step >= period {
                expect(poses.contains(key))
                let opposite = AmmannGrid([copy.matchingPose]).decorations[0]
                expect(copy.origin == copy.matchingPose.vertices[2])
                expect(piece.arrows[0] != opposite.arrows[2])
                for bar in actual {
                    expect(opposite.segments.contains {
                        $0.normal == bar.normal &&
                        ((near(bar.a, $0.a) && near(bar.b, $0.b)) ||
                         (near(bar.a, $0.b) && near(bar.b, $0.a)))
                    })
                }
            } else {
                expect(poses.insert(key).inserted)
            }

            // Check geometric reversibility and the independent projection.
            // Only a compatible marked neighbor can snap back in Strict.
            let patch = Patch([copy])
            for edge in copy.edges {
                let fits = patch.starFootprints(on: edge, kind: neighbor)
                expect(fits.count == 1)
                for placed in patch.placements(on: edge, kind: neighbor, strict: true) {
                    expect(patch.check(placed) == .legal)
                    let returned = Patch([placed]).placements(on: edge.reversed, kind: kind, strict: true)
                    expect(returned.contains { AmmannGrid.sameMarkedTile(copy, $0) })
                }
                let reverse = Patch(fits).starFootprints(on: edge.reversed, kind: kind)
                expect(reverse.count == (isRhomb ? 2 : 1) && reverse.contains(copy.matchingPose))
                let common = AmmannGrid([copy] + fits)
                expect(common.unresolvedCount == 0)
                let neighborBars = neighbor == .hexagon ? 15 : (neighbor == .octSquare ? 6 : 10)
                expect(common.segments.map(\.count) == [bars, neighborBars])
            }
        }
        let sample = OtherTilings.example(kind.family)
        let turned = sample.map { tile -> Tile in
            guard tile.kind == kind else { return tile }
            return Tile(kind, at: tile.vertices[isRhomb ? 2 : 1], turn: tile.turn + period)
        }
        expect(AmmannGrid(turned).unresolvedCount == 0)
        // Neither set of conflicting free motifs may be silently refitted.
        for input in [turned, sample] {
            do {
                _ = try TilingTransform.inflationPreview(input)
                expect(false, test: "Reject mismatched keys before inflation")
            } catch {
                expect(error.localizedDescription.contains("disagree"))
            }
        }
    }
}
