import PenroseCore

extension GeometryTests {
    func holeChecks() {
        expect(HoleSolver.holes(in: []).isEmpty)
        for kind in Kind.allCases { expect(HoleSolver.holes(in: [Tile(kind)]).isEmpty) }

        let p = Vertex(1, 0, 1, 0)
        let rhombs = [
            Tile(.thick, at: p, turn: 8), Tile(.thick, at: p, turn: 2),
            Tile(.thin, at: Vertex(2, 0, 2, -1), turn: 3),
            Tile(.thin, at: Vertex(1, 1, 1, 1), turn: 5)
        ]
        let kites = [
            Tile(.kite, at: Vertex(1, 1, 1, 0), turn: 4),
            Tile(.dart, at: Vertex(0, 1, 1, 1), turn: 6),
            Tile(.kite, at: .unit(2), turn: 2), Tile(.dart, at: p, turn: 5)
        ]
        for (board, missing, word) in [
            (rhombs, Tile(.thick, at: p), "a⁻¹ C⁻¹ A c"),
            (kites, Tile(.kite, at: .unit(2)), "L(T→H) S(H→T) S(T→H) L(H→T)")
        ] {
            expect(HoleSolver.holes(in: Array(board.dropLast())).isEmpty)
            let gaps = HoleSolver.holes(in: board)
            expect(gaps.count == 1)
            let hole = gaps[0]
            expect(hole.word == word && hole.edges == missing.edges)
            expect(HoleSolver.holes(in: board.reversed()).first?.edges == hole.edges)
            guard case .filled(let added) = hole.solve(against: board.reversed()) else {
                expect(false)
                return
            }
            expect(added == [missing])
            expect(HoleSolver.holes(in: board + added).isEmpty)
            guard case .inconclusive = hole.solve(against: board + added) else { expect(false); return }
        }

        // A fifth neighbor touches the missing kite at only one vertex.
        // It conflicts at H/T even though the four edge words are unchanged.
        let conflict = kites + [Tile(.kite)]
        let blocked = HoleSolver.holes(in: conflict)[0]
        expect(blocked.edges == HoleSolver.holes(in: kites)[0].edges)
        guard case .impossible = blocked.solve(against: conflict) else { expect(false); return }

        // Touching holes share one vertex. They are two faces, each a rhomb.
        var touching = [Tile]()
        for i in 0..<4 {
            for j in 0..<4 where !(i == j && (i == 1 || i == 2)) {
                touching.append(Tile(.thick, at: Vertex(i, 0, j, 0)))
            }
        }
        let pair = HoleSolver.holes(in: touching)
        expect(pair.count == 2 && pair.allSatisfy { $0.edges.count == 4 })
        for hole in pair {
            guard case .impossible = hole.solve(against: touching) else { expect(false); return }
        }

        for seed in [Tile(.thick), Tile(.kite)] {
            guard let once = try? TilingTransform.inflate.apply(to: [seed]),
                  let twice = try? TilingTransform.inflate.apply(to: once) else {
                expect(false)
                return
            }
            let shift = Vertex(1 << 43, 0, 0, 0)
            let full = twice.map { $0.translated(by: shift) }
            let boundary = Set(Patch(full).boundary)
            let inside = full.filter { boundary.isDisjoint(with: $0.edges) }
            expect(Set(inside.map(\.kind)).count == 2)
            // Includes both the thin rhomb and a concave dart.
            for missing in inside {
                let board = full.filter { $0 != missing }
                let holes = HoleSolver.holes(in: board)
                expect(holes.count == 1 && Set(holes[0].edges) == Set(missing.edges))
                guard case .filled(let fill) = holes[0].solve(against: board) else {
                    expect(false)
                    return
                }
                expect(fill == [missing])
            }
            var rim = full.filter { !inside.contains($0) }
            let holes = HoleSolver.holes(in: rim)
            expect(holes.count == 1)
            guard case .filled(let fill) = holes[0].solve(against: rim) else {
                expect(false)
                return
            }
            expect(Set(fill) == Set(inside))
            for t in fill {
                expect(Patch(rim).check(t) == .legal)
                rim.append(t)
            }
            expect(Set(Patch(rim).boundary) == boundary)
            expect(HoleSolver.holes(in: rim).isEmpty)
        }

        // Unsupported topology or size must never imply non-fillability.
        func ring(_ n: Int) -> [Tile] {
            var result = [Tile]()
            for i in 0...n {
                for j in 0...n where i == 0 || j == 0 || i == n || j == n {
                    result.append(Tile(.thick, at: Vertex(i, 0, j, 0)))
                }
            }
            return result
        }
        let outer = ring(10)
        let large = HoleSolver.holes(in: outer)
        expect(large.count == 1 && large[0].edges.count == 36)
        guard case .inconclusive = large[0].solve(against: outer) else { expect(false); return }
        let island = ring(4) + [Tile(.thick, at: Vertex(2, 0, 2, 0))]
        let punctured = HoleSolver.holes(in: island)
        expect(punctured.count == 1)
        guard case .inconclusive = punctured[0].solve(against: island) else { expect(false); return }

        decagonHoles()
    }

    // Independent regression against the known ten fillable rotations.
    // Each single edge of the regular decagon carries one exterior thick
    // rhomb. Its second or third side prescribes the desired arrow.
    private func decagonHoles() {
        let key = [1, 1, -1, 1, 1, -1, -1, 1, -1, -1]
        let fillable = Set((0..<10).map { i in Array(key[i...] + key[..<i]) })
        for code in 0..<1024 {
            let signs = (0..<10).map { (code >> $0) & 1 == 1 ? 1 : -1 }
            var p = Vertex.zero
            var board = [Tile]()
            for i in 0..<10 {
                let tile = signs[i] == 1
                    ? Tile(.thick, at: p + .unit(i) - .unit(i + 3), turn: i + 3)
                    : Tile(.thick, at: p - .unit(i + 2), turn: i)
                board.append(tile)
                p = p + .unit(i)
            }
            let gaps = HoleSolver.holes(in: board)
            expect(gaps.count == 1 && gaps[0].edges.map(\.tag) == signs)
            switch gaps[0].solve(against: board) {
            case .filled(let fill):
                expect(fillable.contains(signs) && fill.count == 10)
                expect(Set(Patch(fill).boundary) == Set(gaps[0].edges))
                expect(HoleSolver.holes(in: board + fill).isEmpty)
            case .impossible: expect(!fillable.contains(signs))
            case .ambiguous, .inconclusive: expect(false)
            }
        }
    }
}
