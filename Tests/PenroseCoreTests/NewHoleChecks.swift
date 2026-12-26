import PenroseCore

extension GeometryTests {
    func newHoleChecks() {
        func outside(_ side: Edge, _ kind: Kind) -> Tile {
            Tile(kind, at: side.b, turn: side.reversed.direction)
        }

        func recover(_ rim: [Tile], _ missing: [Tile], word: String? = nil, broken: Bool = false) {
            let ideal = rim + missing
            let proposed = Patch(ideal)
            expect(proposed.incompatibleStars.isEmpty)
            expect((!proposed.mismatchedEdges.isEmpty || !proposed.mismatchedVertices.isEmpty) == broken)
            let holes = HoleSolver.holes(in: rim)
            expect(holes.count == 1)
            let hole = holes[0]
            expect(Set(hole.edges) == Set(Patch(missing).boundary))
            expect(HoleSolver.holes(in: rim.reversed()).first?.edges == hole.edges)
            if let word { expect(hole.word == word) }
            if broken {
                // The outline and stars admit the missing pieces, but the
                // independently placed free motifs disagree at this rim.
                guard case .impossible = hole.solve(against: rim) else { expect(false); return }
                return
            }
            guard case .filled(let fill) = hole.solve(against: rim) else { expect(false); return }
            expect(Set(fill.map(\.matchingPose)) == Set(missing.map(\.matchingPose)))
            var patch = rim
            for tile in fill {
                expect(Patch(patch).check(tile) == .legal)
                patch.append(tile)
            }
            expect(HoleSolver.holes(in: patch).isEmpty)
            guard case .inconclusive = hole.solve(against: patch) else { expect(false); return }
        }

        // Construct collars by hand, independently of the attachment solver.
        let cases: [(Kind, [Kind], String)] = [
            (.octSquare, [.octRhomb], "0° 90° 180° 270°"),
            (.octRhomb, [.octSquare], "0° 45° 180° 225°"),
            (.dodecSquare, [.hexagon], "0° 90° 180° 270°"),
            (.dodecRhomb, [.dodecSquare], "0° 30° 180° 210°"),
            (.hexagon, [.dodecSquare, .dodecRhomb], "0° 60° 120° 180° 240° 300°"),
            (.triSquare, [.triangle], "0° 90° 180° 270°"),
            (.triangle, [.triSquare], "0° 120° 240°")
        ]
        for (kind, neighbors, word) in cases {
            let order = kind.family.order
            let shift = Vertex(1 << 42, -1 << 40, 0, 0, order: order)
            for turn in 0..<order {
                let center = Tile(kind, at: shift, turn: turn)
                let rim = center.edges.enumerated().map { i, edge in
                    outside(edge, neighbors[i % neighbors.count])
                }
                recover(rim, [center], word: turn == 0 ? word : nil, broken: kind.family.hasA1Markings)
            }
        }

        // Cut marked collars from the examples for all 52 decorated turns.
        // Shift after registering to exercise large, exact coordinates.
        for family in [Family.octagonal, .socolar] {
            let sample = AmmannGrid.preservingFit(OtherTilings.example(family))
            let exterior = Set(Patch(sample).boundary.map(\.a))
            let shift = Vertex(1 << 42, -1 << 40, 0, 0, order: family.order)
            for kind in Kind.allCases where kind.family == family {
                let center = sample.first { $0.kind == kind && exterior.isDisjoint(with: $0.vertices) }!
                let sides = Set(center.edges.map(\.reversed))
                let rim = sample.filter { !sides.isDisjoint(with: $0.edges) }
                for turn in 0..<family.order {
                    func moved(_ tile: Tile) -> Tile {
                        Tile(tile.kind, at: tile.origin.rotated(by: turn) + shift, turn: tile.turn + turn)
                            .carryingMarkings(of: tile)
                    }
                    recover(rim.map(moved), [moved(center)])
                }
            }
        }

        // Eight acute rhomb corners, with a square in each exterior notch.
        let octants = (0..<8).map { Tile(.octRhomb, turn: $0) }
        let squares = (0..<8).map { Tile(.octSquare, at: .unit($0, order: 8), turn: $0 - 1) }
        recover(squares, octants, broken: true)
        let star = AmmannGrid.preservingFit(squares + octants)
        recover(Array(star.prefix(8)), Array(star.suffix(8)))

        let wheel = stride(from: 0, to: 12, by: 2).map { Tile(.triangle, turn: $0) }
        let collar = Patch(wheel).boundary.map { outside($0, .triSquare) }
        recover(collar, wheel)
        ambiguousStampfliHole()

        // The same area as one hexagon and three rhombs also allows one
        // hexagon, a square and one rhomb. The latter cannot fit this rim.
        let center = Tile(.hexagon)
        var gap = [center], rim = [Tile]()
        for (i, e) in center.edges.enumerated() {
            if i.isMultiple(of: 2) {
                let r = outside(e, .dodecRhomb)
                gap.append(r)
                for side in r.edges {
                    if side.direction == e.direction { rim.append(outside(side, .dodecSquare)) }
                    if side.direction == e.direction + 1 { rim.append(outside(side, .hexagon)) }
                }
            } else {
                rim.append(outside(e, .dodecSquare))
            }
        }
        recover(rim, gap, broken: true)

        // A 2×1 octagonal hole. Each square alone agrees with the rim and the
        // two squares agree with one another. Together they require 221111 at
        // the lower midpoint, which is absent from the vertex atlas.
        let x = Vertex.unit(0, order: 8), y = Vertex.unit(2, order: 8)
        let fan = (4...7).map { Tile(.octRhomb, turn: $0) }
        let ring = fan + [Tile(.octRhomb, at: y + x, turn: 6),
                          Tile(.octRhomb, at: y - x, turn: 5),
                          Tile(.octRhomb, at: y), Tile(.octRhomb, at: y, turn: 3)]
        let left = Tile(.octSquare, at: .unit(4, order: 8)), right = Tile(.octSquare)
        for pieces in [ring, [left, right], ring + [left], ring + [right]] {
            expect(Patch(pieces).incompatibleStars.isEmpty)
        }
        expect(!Patch(ring + [left, right]).incompatibleStars.isEmpty)
        expect(Patch(ring + [left]).check(right) == .mismatch)
        let blocked = HoleSolver.holes(in: ring)
        expect(blocked.count == 1 && blocked[0].edges.count == 6)
        guard case .impossible = blocked[0].solve(against: ring) else { expect(false); return }
    }

    private func ambiguousStampfliHole() {
        // Two different orientations of the 18-piece wheel have exactly
        // the same outer dodecagon. A triangle on each side admits both.
        func wheel(_ offset: Int) -> [Tile] {
            var pieces = [Tile]()
            for k in stride(from: offset, to: 12, by: 2) {
                pieces.append(Tile(.triangle, turn: k))
                pieces.append(Tile(.triSquare, at: .unit(k, order: 12), turn: k + 1))
                pieces.append(Tile(.triangle, at: .unit(k + 2, order: 12), turn: k + 1))
            }
            return pieces
        }
        let a = wheel(0), b = wheel(1)
        let sides = Patch(a).boundary
        expect(Set(a) != Set(b) && Set(sides) == Set(Patch(b).boundary))
        let rim = sides.map { Tile(.triangle, at: $0.b, turn: $0.reversed.direction) }
        for solution in [a, b] {
            var placed = rim
            for tile in solution {
                expect(Patch(placed).check(tile) == .legal)
                placed.append(tile)
            }
            expect(HoleSolver.holes(in: placed).isEmpty)
        }
        for board in [rim, Array(rim.reversed())] {
            let holes = HoleSolver.holes(in: board)
            guard holes.count == 1, case .ambiguous = holes[0].solve(against: board) else {
                expect(false, test: "Never select the first matching wheel")
                return
            }
            let forced = Set(BoundaryAnalysis(board).moves)
            expect(forced.isDisjoint(with: a) && forced.isDisjoint(with: b))
        }
    }
}
