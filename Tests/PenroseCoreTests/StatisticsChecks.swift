import Foundation
import PenroseCore

extension GeometryTests {
    func statisticsChecks() {
        func stats(_ tiles: [Tile]) -> PatchStatistics { PatchStatistics(tiles, patch: Patch(tiles)) }
        let empty = stats([])
        expect(empty.holes == 0 && empty.area == 0 && empty.exposedEdges == 0)
        func square(_ x: Int, _ y: Int) -> Tile {
            Tile(.triSquare, at: Vertex(x, 0, 0, y, order: 12))
        }
        // A square annulus, with and without a separate island in the hole.
        var ring = [Tile]()
        for x in 0...4 {
            for y in 0...4 where x == 0 || x == 4 || y == 0 || y == 4 { ring.append(square(x, y)) }
        }
        let annulus = stats(ring)
        expect(annulus.counts == [.triSquare: 16] && abs(annulus.area - 16) < 1e-10)
        expect(annulus.holes == 1 && annulus.exposedEdges == 32)
        expect(stats(ring + [square(2, 2)]).holes == 1)
        expect(stats(ring.filter { $0 != square(0, 2) }).holes == 0)
        // Four point contacts can enclose a hole without any shared edges.
        let cross = stats([square(0, 1), square(1, 0), square(2, 1), square(1, 2)])
        expect(cross.holes == 1 && cross.exposedEdges == 16)
        let word = "++-++--+--"
        let collar = Decapod.exterior(word)
        let outside = stats(collar)
        expect(outside.holes == 1 && outside.exposedEdges == 40 && outside.edgeDefects == 0)
        let filled = stats(collar + Decapod.filling(word)!)
        expect(filled.holes == 0 && filled.exposedEdges == 30)
        expect(abs(filled.area - outside.area - 2.5 / tan(Double.pi / 10)) < 1e-9)
        for kind in [Kind.c4Octagon, .f4Dodecagon] {
            let tile = Tile(kind, turn: 3)
            let n = kind.family.order, v = tile.vertices[0].point
            let r2 = Double(v.x * v.x + v.y * v.y)
            let polygon = stats([tile])
            expect(polygon.holes == 0 && polygon.exposedEdges == n && polygon.area > 0)
            expect(abs(polygon.area - Double(n) * r2 * sin(2 * .pi / Double(n)) / 2) < 1e-8)
        }
        let thick = Tile(.thick)
        let patch = Patch([thick])
        let defect = patch.boundary.flatMap { patch.placements(on: $0, kind: .thin, strict: false) }
            .first { patch.check($0) == .mismatch }!
        let pair = stats([thick, defect])
        expect(pair.edgeDefects == 1 && pair.vertexDefects == 0 && pair.holes == 0)
    }
}
