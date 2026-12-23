import Foundation
import PenroseCore

extension GeometryTests {
    func checkExterior() {
        for family in Family.allCases {
            expect(AmmannInference.exterior.supports(family) == (family == .rhombs))
        }

        let plus = "++++++++++"
        let collar = Decapod.exterior(plus)
        expect(BoundaryAnalysis(collar, extrapolating: .all).lineConflict)

        // Opposite signs line up across the hole. Even a word with no
        // interrupted bars need not have a matching rhomb filling.
        expect(Decapod.filling("+++++-----") == nil)
        if CommandLine.arguments.contains("--all-decapods") {
            for mask in 0..<1024 {
                let word = (0..<10).map { mask & (1 << $0) == 0 ? "-" : "+" }.joined()
                checkCollar(word, shift: .zero)
            }
            print("Checked the first exterior round for all 1,024 decapod words at L = 2.")
        } else {
            for word in [plus, "-+-++--+--", "+++++-----", "++-++--+--"] {
                checkCollar(word, shift: .zero)
            }
        }
        checkCollar("-+-++--+--", shift: Vertex(7, -1, 4, -2))

        // The thin alternative fits the right flank of the bottom worm.
        // Its vertical bar at x = 1/2 − 1/(4φ) would cross the hole, but
        // first crosses a thin rhomb that has no such bar on this side.
        let wrong = Tile(.thin, at: Vertex(2, -2, -1, -3), turn: 2)
        let witness = Tile(.thin, at: Vertex(1, -2, 0, -3), turn: 6)
        expect(collar.contains(witness) && Patch(collar).check(wrong) == .legal)
        let bad = BoundaryAnalysis(collar + [wrong], extrapolating: .exterior)
        guard let report = bad.exterior else { return expect(false) }
        expect(report.collisions.contains(wrong) && report.collisions.contains(witness))
        expect(report.collisions.isDisjoint(with: bad.moves))
        expect(report.collisionEdges.isDisjoint(with: bad.forcedEdges))
        expect(bad.canPlace && !report.collisionEdges.isEmpty)
        let reversed = BoundaryAnalysis([wrong] + Array(collar.reversed()), extrapolating: .exterior)
        expect(Set(reversed.moves) == Set(bad.moves) && reversed.exterior?.collisions == report.collisions)
        expect(reversed.exterior?.collisionEdges == report.collisionEdges)

        // A decagonal rim with a detached rhomb inside is not an empty core.
        let island = Tile(.thick, at: Vertex.near(CGPoint(x: -0.65, y: -0.48)))
        expect(Patch(collar).check(island) == .legal)
        let occupied = BoundaryAnalysis(collar + [island], extrapolating: .exterior)
        expect(occupied.exterior?.cores.isEmpty == true)

        // Two individually consistent forced tiles may contradict one
        // another. Never pick a winner by order.
        let pair = [Tile(.thick), Tile(.thick, at: Vertex(-2, 0, -2, 0), turn: 5)]
        let whole = BoundaryAnalysis(pair, extrapolating: .all)
        let partial = BoundaryAnalysis(pair, extrapolating: .exterior)
        let backward = BoundaryAnalysis(Array(pair.reversed()), extrapolating: .exterior)
        let rejected = Set(whole.moves).subtracting(partial.moves)
        expect(!whole.canPlace && rejected.count >= 2 && partial.exterior?.collisions == rejected)
        expect(backward.exterior?.collisions == rejected && Set(backward.moves) == Set(partial.moves))

        // Use the long worms as a second source of exact known tiles.
        let word = "-+-++--+--"
        var patch = Decapod.exterior(word, wormLength: 8)
        let known = Set(Decapod.exterior(word, wormLength: 9).dropFirst(patch.count))
        for _ in 0..<5 {
            let a = BoundaryAnalysis(patch, extrapolating: .exterior)
            expect(a.canPlace && a.exterior?.cores.count == 1)
            expect(a.exterior?.collisions.isEmpty == true && a.blockedEdges.isEmpty)
            patch += a.moves
        }
        expect(known.isSubset(of: patch))
        expect(Patch(patch).mismatchedEdges.isEmpty)
    }

    private func checkCollar(_ word: String, shift: Vertex) {
        let signs = Array(word)
        let seed = Decapod.exterior(word).map { $0.translated(by: shift) }
        let growth = BoundaryAnalysis(seed, extrapolating: .exterior)
        guard let report = growth.exterior, report.cores.count == 1 else { return expect(false) }
        let rim = report.cores[0].edges
        expect(rim.count == 10 && report.rim == Set(rim.map(\.reversed)))
        expect(report.rim.isDisjoint(with: growth.forcedEdges + growth.blockedEdges))
        expect(report.collisions.isEmpty && report.collisionEdges.isEmpty)

        // The midpoint marks reflect to midpoint marks. The remaining
        // pair differs iff the opposite signs agree, leaving two chords
        // at offsets ±(1/2 - 1/(4φ)) from the diameter.
        let phi = (1 + sqrt(CGFloat(5))) / 2
        let offset = 0.5 - 1 / (4 * phi)
        let height = phi * sin(2 * CGFloat.pi / 5)
        var chords = report.interruptions
        for j in 0..<5 where signs[j] == signs[j + 5] {
            let n = Vertex.unit(j).point
            for x in [-offset, offset] {
                func end(_ y: CGFloat) -> CGPoint {
                    CGPoint(x: shift.point.x + x * n.x - y * n.y,
                            y: shift.point.y + x * n.y + y * n.x)
                }
                func near(_ a: CGPoint, _ b: CGPoint) -> Bool {
                    hypot(a.x - b.x, a.y - b.y) < 1e-7
                }
                guard let i = chords.firstIndex(where: {
                    (near($0.a, end(height)) && near($0.b, end(-height))) ||
                    (near($0.b, end(height)) && near($0.a, end(-height)))
                }) else { return expect(false, test: "Missing chord on axis \(j)") }
                chords.remove(at: i)
            }
        }
        expect(chords.isEmpty)

        // Independent first-ring fixture. At the bottom tip the lateral
        // thick rhombs have fixed poses. The third thick rhomb enters the
        // next worm cell on the side determined by the rim arrow.
        var expected = Set<Tile>()
        for j in 0..<10 {
            let a = Vertex.unit(j), b = Vertex.unit(j + 1)
            let c = Vertex.unit(j + 2), d = Vertex.unit(j + 3)
            let left = shift + a - b - b - b - c - d - d - d
            let right = left + a + c - d
            expected.insert(Tile(.thick, at: left, turn: j + 2))
            expected.insert(Tile(.thick, at: right, turn: j + 1))
            expected.insert(signs[j] == "+" ? Tile(.thick, at: right, turn: j + 3)
                                            : Tile(.thick, at: left, turn: j))
        }
        expect(growth.moves.count == 30 && Set(growth.moves) == expected)
        expect(Set(growth.lineMoves) == expected)
        var grown = seed
        for tile in growth.moves {
            expect(Patch(grown).check(tile) == .legal)
            grown.append(tile)
        }
        expect(HoleSolver.holes(in: grown).contains { $0.edges == rim })
    }
}
