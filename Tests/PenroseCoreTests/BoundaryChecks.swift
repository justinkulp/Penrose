import PenroseCore

extension GeometryTests {
    func boundaryChecks() {
        compareBoundary([])
        let dart = Tile(.dart)
        let notch = BoundaryAnalysis([dart])
        let base = Vertex(1, 0, 1, 0)
        expect(notch.forcedEdges == [dart.edges[1], dart.edges[2]])
        expect(notch.moves == [Tile(.kite, at: base, turn: 6), Tile(.kite, at: base, turn: 4)])
        expect(!notch.forcedConflict && notch.blockedEdges.isEmpty)
        let limit = BoundaryAnalysis([Tile(.dart, at: Vertex(1 << 48, 0, 0, 0))])
        expect(!limit.canPlace && limit.moves.isEmpty && limit.precisionWarning != nil)
        expect(!limit.forcedConflict && !limit.lineConflict && limit.blockedEdges.isEmpty)

        // Two 144° corners leave 72°. Both edges require the same thick rhomb.
        let pair = [Tile(.thin), Tile(.thin, turn: 4)]
        let gap = BoundaryAnalysis(pair)
        expect(gap.forcedEdges == [pair[0].edges[0], pair[1].edges[3]])
        expect(gap.moves == [Tile(.thick, turn: 8)])
        expect(!gap.forcedConflict && gap.blockedEdges.isEmpty)

        let stalled = [Tile(.thin), Tile(.thin, at: Vertex(1, 0, 0, 1), turn: 4)]
        let blocked = BoundaryAnalysis(stalled)
        expect(blocked.blockedEdges == [stalled[0].edges[2], stalled[1].edges[1]])
        expect(blocked.moves.isEmpty && !blocked.forcedConflict)

        // In each example every edge has a legal neighbor. The forced
        // additions disagree on a shared arrow in P3 and overlap in P2.
        let p = Vertex(2, -1, 1, -1)
        let disagree = [Tile(.thick), Tile(.thick, at: p, turn: 2),
                        Tile(.thick, at: p), Tile(.thin, at: p, turn: 6)]
        let arrows = BoundaryAnalysis(disagree)
        expect(arrows.moves == [Tile(.thin, turn: 6), Tile(.thick, at: p, turn: 4)])
        expect(arrows.forcedConflict && arrows.blockedEdges.isEmpty)
        let collide = [Tile(.kite), Tile(.dart, at: .unit(2), turn: 5), Tile(.dart, at: .unit(0), turn: 5)]
        let overlap = BoundaryAnalysis(collide)
        expect(overlap.moves.count == 6 && overlap.forcedConflict && overlap.blockedEdges.isEmpty)

        // Exercise the spatial index with separate incomplete fivefold stars
        // on both sides of the axes, then add a conflicting cluster.
        for (kind, conflict) in [(Kind.thick, disagree), (.dart, collide)] {
            var many: [Tile] = []
            for i in 0..<17 {
                let shift = Vertex(9 * (i % 4) - 14, 0, 9 * (i / 4) - 14, 0)
                many += (0..<4).map { Tile(kind, at: shift, turn: 2 * $0) }
            }
            if kind == .thick { many += stalled.map { $0.translated(by: Vertex(-40, 0, 0, 0)) } }
            compareBoundary(many)
            compareBoundary(many + conflict.map { $0.translated(by: Vertex(40, 0, 0, 0)) })
        }
    }

    // Exhaust every rotation of both prototiles against the entire board.
    // Do not use the placement generator or any spatial filtering.
    private func compareBoundary(_ tiles: [Tile]) {
        let patch = Patch(tiles)
        let kinds = Kind.allCases.filter { $0.family == tiles.first?.kind.family }
        let poses = kinds.flatMap { kind in (0..<10).map { Tile(kind, turn: $0) } }
        var forced: [Edge] = [], blocked: [Edge] = [], moves: [Tile] = []
        var conflict = false
        for edge in patch.boundary {
            var fits: [Tile] = []
            for pose in poses {
                for side in pose.edges where side.tag == -edge.tag {
                    let shift = edge.b - side.a
                    guard side.b + shift == edge.a else { continue }
                    let tile = pose.translated(by: shift)
                    if patch.check(tile) == .legal { fits.append(tile) }
                }
            }
            if fits.isEmpty { blocked.append(edge) }
            if fits.count == 1 {
                forced.append(edge)
                if !moves.contains(fits[0]) {
                    if Patch(moves).check(fits[0]) != .legal { conflict = true }
                    moves.append(fits[0])
                }
            }
        }
        let analysis = BoundaryAnalysis(tiles)
        expect(analysis.forcedEdges == forced)
        expect(analysis.blockedEdges == blocked)
        expect(analysis.moves == moves)
        expect(analysis.forcedConflict == conflict)
    }
}
