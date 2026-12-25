import Foundation
import PenroseCore

extension GeometryTests {
    /// Socolar, Phys. Rev. B 39 (1989), Figs. 1(b), 5(a,c). Read the
    /// printed tile arrow in 45° steps using just the clipped key wedges
    /// and edge signs. No access to a registration or a substitution row.
    private func octagonalFigureArrow(_ tile: Tile) -> Int? {
        let edges = tile.edges
        let marks = AmmannGrid(placed: [tile]).decorations[0].arrows
        guard marks.count == 4 else { return nil }
        if tile.kind == .octSquare {
            // The arrow points to the corner with two outgoing bonds.
            guard let i = marks.indices.first(where: {
                marks[$0].edgeSign > 0 && marks[($0+3)%4].edgeSign < 0
            }) else { return nil }
            return (edges[i].direction + 5) % 8
        }
        // A + sector goes from a short to a long radius. The middle
        // sectors of the two obtuse corners distinguish the acute tips.
        let radial = [-1,1,1,-1,1,-1,-1,1]
        func sector(_ i: Int, _ offset: Int) -> Int {
            radial[(edges[i].direction + offset + 8 - marks[i].vertexDirection/2) % 8]
        }
        guard let tip = [0,2].first(where: { sector($0+1, 1) > 0 }) else { return nil }
        // The bend selects one of the two sides at the tail of the arrow.
        return (edges[tip].direction + (sector(tip, 0) < 0 ? 1 : 0)) % 8
    }

    func octagonalSubstitutionChecks() throws {
        // Black dots of Fig. 1(b), with the leftmost dot at the origin.
        // b, u and l are 1+√2 along the east, NE and SE rays respectively.
        let z = Vertex.zero(order: 8)
        let b = Vertex(1,1,0,-1, order: 8)
        let u = Vertex(1,1,1,0, order: 8)
        let l = Vertex(1,0,-1,-1, order: 8)
        typealias Face = (Kind, Vertex, Int, Int) // shape, corner, first edge, arrowhead
        let rhomb: [Face] = [
            (.octRhomb,z,0,0), (.octRhomb,b+u,4,5), (.octRhomb,b,2,6),
            (.octSquare,u,4,1), (.octSquare,u,7,4), (.octSquare,b,0,5), (.octSquare,b,3,0)
        ]
        let square: [Face] = [
            (.octRhomb,z,7,0), (.octRhomb,z,0,0), (.octRhomb,l,1,2), (.octRhomb,u,6,6),
            (.octSquare,b,3,0), (.octSquare,u,4,1), (.octSquare,l,2,7),
            (.octSquare,l+u,4,1), (.octSquare,l+u,2,7)
        ]

        func rotated(_ tile: Tile, _ k: Int) -> Tile {
            Tile(tile.kind, at: tile.origin.rotated(by: k), turn: tile.turn+k).carryingMarkings(of: tile)
        }
        func check(_ source: Tile, arrow: Int, diagram: [Face]) throws {
            for k in 0..<8 {
                let parent = rotated(source, k)
                expect(octagonalFigureArrow(parent) == (arrow+k) % 8)
                let output = try TilingTransform.inflationPreview([parent])
                expect(output.warning == nil)
                let groups = Dictionary(grouping: output.tiles, by: \.matchingPose)
                expect(output.tiles.count == diagram.count && groups.count == diagram.count)
                for (kind, v, turn, head) in diagram {
                    let pose = rotated(Tile(kind, at: v, turn: turn), k).matchingPose
                    expect(groups[pose]?.first.flatMap(octagonalFigureArrow) == (head+k) % 8,
                           test: "Socolar Fig. 1(b), \(parent.kind) turn \(k), child \(pose)")
                }
                // Each second-round face must also be obtained from a
                // single marked parent. Shared squares count only once.
                let batch = try TilingTransform.inflationPreview(output.tiles.reversed())
                let single = try output.tiles.flatMap { try TilingTransform.inflationPreview([$0]).tiles }
                expect(batch.warning == nil && Set(batch.tiles) == Set(single),
                       test: "Reordering and sharing whole rim squares preserve every child mark")
                expect(Set(batch.tiles.map(\.matchingPose)).count == batch.tiles.count)
            }
        }
        try check(Tile(.octRhomb), arrow: 1, diagram: rhomb)
        try check(Tile(.octSquare, at: .unit(1, order: 8), turn: 5), arrow: 4, diagram: square)
    }
}
