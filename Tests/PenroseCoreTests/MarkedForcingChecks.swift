import Foundation
import PenroseCore

extension GeometryTests {
    func markedForcingChecks() throws {
        // The same physical motif may start at another corner. Compare
        // arrows by directed edge and bars in a common frame near zero.
        func checkMotif(_ actual: Tile, _ expected: Tile) {
            expect(actual.kind == expected.kind && Set(actual.edges) == Set(expected.edges))
            let delta = Vertex.zero(order: expected.origin.order) - expected.origin
            let pair = [expected, actual].map { $0.translated(by: delta) }
            let marks = AmmannGrid(placed: pair).decorations
            func arrows(_ i: Int) -> [Edge: OriginalArrow] {
                expect(marks[i].arrows.count == pair[i].edges.count)
                return Dictionary(uniqueKeysWithValues: zip(pair[i].edges, marks[i].arrows))
            }
            expect(arrows(0) == arrows(1), test: "Restore edge signs and complete vertex keys")
            compareBars(marks[0].segments, marks[1].segments)
        }

        let cases = [Tile(.octSquare, at: Vertex(1, 1, -1, -1, order: 8)),
                     Tile(.dodecSquare, at: Vertex(0, 0, -1, 0, order: 12), turn: 2)]
        for footprint in cases {
            let family = footprint.kind.family
            let sample = AmmannGrid.preservingFit(OtherTilings.example(family))
            try checkManualMarkings(sample, family: family)
            guard let square = sample.first(where: { $0.matchingPose == footprint }) else {
                expect(false, test: "Missing \(family) sample square")
                return
            }
            let rest = sample.filter { $0 != square }
            let children = try OtherTilings.inflate(sample)
            func recover(_ board: [Tile], _ missing: Tile, inflate: Bool = false) throws {
                let rim = Set(missing.edges.map(\.reversed))
                let report = BoundaryAnalysis(board)
                expect(report.canPlace && rim.isSubset(of: report.forcedEdges))
                let forced = report.moves.filter { $0.matchingPose == missing.matchingPose }
                expect(forced.count == 1, test: "Only one marked square across four edges")
                let holes = HoleSolver.holes(in: board)
                guard holes.count == 1, case .filled(let fill) = holes[0].solve(against: board),
                      fill.count == 1 else {
                    expect(false, test: "Unique marked \(family) hole")
                    return
                }
                checkMotif(forced[0], missing)
                checkMotif(fill[0], missing)
                if inflate {
                    let restored = try TilingTransform.inflationPreview(board + fill)
                    expect(restored.warning == nil && Set(restored.tiles) == Set(children),
                           test: "The repaired \(family) sample has the original marked children")
                }
            }
            try recover(rest, square, inflate: true)
            try recover(Array(rest.reversed()), square)
            let shift = Vertex(1 << 36, -5, 3, 1, order: family.order)
            func moved(_ t: Tile) -> Tile {
                Tile(t.kind, at: t.origin.rotated(by: 1) + shift, turn: t.turn + 1)
                    .carryingMarkings(of: t)
            }
            try recover(rest.map(moved), moved(square))

            // No surviving tile touches the center. New tiles must agree
            // with one another there as well as with the fixed rim.
            let center = Vertex.zero(order: family.order)
            let star = sample.filter { $0.vertices.contains(center) }
            let collar = sample.filter { !$0.vertices.contains(center) }
            let gaps = HoleSolver.holes(in: collar)
            guard gaps.count == 1, case .filled(let fill) = gaps[0].solve(against: collar) else {
                expect(false, test: "Unique marked \(family) center")
                return
            }
            expect(fill.count == star.count)
            for face in star {
                let matches = fill.filter { $0.matchingPose == face.matchingPose }
                expect(matches.count == 1)
                checkMotif(matches[0], face)
            }

            if family == .socolar {
                try checkAmbiguousBoundary(sample, children: children)
                try checkHiddenKey(rest, missing: square)
            }
        }
    }

    private func checkManualMarkings(_ sample: [Tile], family: Family) throws {
        let oct = family == .octagonal
        let rhomb = Tile(oct ? .octRhomb : .dodecRhomb)
        let board = Patch([rhomb])
        // The square fits the unmarked star. Both arrows follow their own
        // CCW walk and a bar crosses the seam at a different offset.
        let square = oct ? Tile(.octSquare, at: Vertex(0, 0, -1, 0, order: 8))
                         : Tile(.dodecSquare, at: Vertex(2, 0, -1, 0, order: 12), turn: 1)
        let i = oct ? 0 : 1, edge = rhomb.edges[i]
        let art = AmmannGrid(placed: [rhomb, square]).decorations
        expect(edge.reversed == square.edges[2])
        expect(board.starFootprints(on: edge, kind: square.kind).contains(square))
        expect(art[0].arrows[i].edgeSign == art[1].arrows[2].edgeSign)
        expect(board.check(square) == .mismatch, test: "\(family) rejects a broken marked seam")
        expect(Patch([square]).check(rhomb) == .mismatch)
        expect(Patch([square, rhomb]).mismatchedEdges.count == 1)
        for strict in [true, false] {
            let offered = board.placements(on: edge, kind: square.kind, strict: strict)
            expect(offered.contains { AmmannGrid.sameMarkedTile($0, square) } == !strict,
                   test: "Only Defect offers the incompatible \(family) square")
        }

        // Only the complete key at zero changes (0031 → 5031 or 5058 → 7058).
        // A point neighbor sees that key. A neighbor across the opposite
        // side admits both motifs of the same rhomb.
        let data = Data("""
        {"kind":"\(rhomb.kind.rawValue)","origin":[0,0,0,0,\(family.order)],"turn":0,
         "a1":{"x":\(oct ? 0.125 : 0.25),"y":\(oct ? -0.125 : -0.09375),"m":1,"n":1,"turn":0,"tieTurn":0}}
        """.utf8)
        let alternate = try JSONDecoder().decode(Tile.self, from: data)
        let marks = AmmannGrid(placed: [rhomb, alternate]).decorations
        compareBars(marks[0].segments, marks[1].segments)
        let a = marks[0].arrows, b = marks[1].arrows
        expect(a.dropFirst() == b.dropFirst() && a[0] != b[0] && a[0].edgeSign == b[0].edgeSign)
        let corner = Tile(rhomb.kind, turn: oct ? 2 : 4)
        let remote = Tile(oct ? .octSquare : .hexagon, at: .unit(1, order: family.order))
        guard let point = sample.first(where: { $0.matchingPose == corner }),
              let side = sample.first(where: { $0.matchingPose == remote }) else {
            expect(false, test: "Missing \(family) contact fixtures")
            return
        }
        expect(Set(point.vertices).intersection(rhomb.vertices) == [rhomb.origin])
        expect(Patch([point]).check(rhomb) == .legal)
        expect(Patch([point]).check(alternate) == .mismatch)
        expect(Patch([alternate]).check(point) == .mismatch)
        let defect = Patch([point, alternate])
        expect(defect.mismatchedEdges.isEmpty && defect.mismatchedVertices == [rhomb.origin])

        let isolated = Patch([side])
        let fits = isolated.placements(on: side.edges[0], kind: rhomb.kind, strict: true)
            .filter { $0.matchingPose == rhomb }
        expect(fits.count == (oct ? 4 : 3), test: "Enumerate every distinct legal \(family) marking")
        for allowed in [rhomb, alternate] {
            expect(isolated.check(allowed) == .legal)
            expect(fits.filter { AmmannGrid.sameMarkedTile($0, allowed) }.count == 1)
        }
        for arrangement in [[point, side], [side, point]] {
            let constrained = Patch(arrangement)
            let choices = constrained.placements(on: side.edges[0], kind: rhomb.kind, strict: true)
                .filter { $0.matchingPose == rhomb }
            expect(choices.count == 1 && AmmannGrid.sameMarkedTile(choices[0], rhomb))
            expect(constrained.check(alternate) == .mismatch)
        }
    }

    private func checkAmbiguousBoundary(_ board: [Tile], children: [Tile]) throws {
        // Reproduce the geometry-only count independently of automatic
        // placement. Each of these footprints admits multiple decorations.
        let patch = Patch(board)
        let kinds: [Kind] = [.dodecSquare, .dodecRhomb, .hexagon]
        var singles = [Edge: Tile]()
        for edge in patch.boundary {
            let fits = kinds.flatMap { patch.starFootprints(on: edge, kind: $0) }
            if fits.count == 1 { singles[edge] = fits[0] }
        }
        let footprints = Set(singles.values.map(\.matchingPose))
        expect(singles.count == 24 && footprints.count == 18)
        let first = BoundaryAnalysis(board)
        // Three exposed rhombs were forced only because the registration
        // table could express just one of the three permitted acute keys.
        // Each of the three assignments has its own compatible inflation.
        var lostChoices = 0
        for edge in patch.boundary {
            let fits = kinds.flatMap { patch.placements(on: edge, kind: $0, strict: true) }
            guard fits.filter(\.hasA1Registration).count == 1 else { continue }
            lostChoices += 1
            expect(fits.count == 3 && fits.allSatisfy { $0.kind == .dodecRhomb })
            expect(Set(fits.map(\.matchingPose)).count == 1)
            let signatures = AmmannGrid(placed: fits).decorations.map { $0.arrows.compactMap(\.socolarKey) }
            expect(Set(signatures).count == 3)
            for choice in fits {
                let extended = try OtherTilings.inflate(board + [choice])
                let added = try OtherTilings.inflate([choice])
                expect(Set(extended) == Set(children + added), test: "Compatible alternatives preserve placed children")
            }
        }
        expect(lostChoices == 3)
        expect(!first.canPlace && first.moves.isEmpty && first.blockedEdges.isEmpty)
        for input in [board, Array(board.reversed())] {
            let report = BoundaryAnalysis(input)
            expect(Set(report.moves) == Set(first.moves))
            expect(footprints.isDisjoint(with: report.moves.map(\.matchingPose)))
            expect(Set(singles.keys).isDisjoint(with: report.forcedEdges + report.blockedEdges),
                   test: "Ambiguous marked fits remain open")
        }

        // One exposed square has two compatible keys in exactly the same
        // pose. Neither set of disputed children belongs to the input.
        let alternatives = try JSONDecoder().decode([Tile].self, from: Data("""
        [
          {"kind":"dodecSquare","origin":[3,4,0,-2,12],"turn":5,
           "a1":{"x":-0.3125,"y":0.28125,"m":1,"n":2,"turn":0,"tieTurn":0}},
          {"kind":"dodecSquare","origin":[3,4,0,-2,12],"turn":5,
           "a1":{"x":0.0625,"y":0.328125,"m":1,"n":2,"turn":0,"tieTurn":0}}
        ]
        """.utf8))
        expect(footprints.contains(alternatives[0].matchingPose))
        expect(alternatives[0].matchingPose == alternatives[1].matchingPose)
        let branches = try alternatives.map { choice -> Set<Tile> in
            expect(patch.check(choice) == .legal)
            let enlarged = try TilingTransform.inflationPreview(board + [choice])
            let fringe = try OtherTilings.inflate([choice])
            expect(Set(enlarged.tiles) == Set(children + fringe))
            return Set(fringe)
        }
        let disputed = branches[0].symmetricDifference(branches[1])
        expect(!disputed.isEmpty && disputed.isDisjoint(with: children))
    }

    private func checkHiddenKey(_ rest: [Tile], missing: Tile) throws {
        // A different legal rhomb motif changes just the complete key at
        // the origin, where it meets the missing square at one point.
        let data = Data("""
        {"kind":"dodecRhomb","origin":[0,0,0,0,12],"turn":0,
         "a1":{"x":0.25,"y":-0.09375,"m":1,"n":1,"turn":0,"tieTurn":0}}
        """.utf8)
        let changed = try JSONDecoder().decode(Tile.self, from: data)
        guard let i = rest.firstIndex(where: { $0.matchingPose == changed.matchingPose }) else {
            expect(false, test: "Missing point contact")
            return
        }
        let pair = [rest[i], changed]
        expect(Set(changed.vertices).intersection(missing.vertices) == [changed.origin])
        let marks = AmmannGrid(placed: pair).decorations
        expect(marks[0].segments == marks[1].segments)
        let a = marks[0].arrows, b = marks[1].arrows
        expect(a.map(\.vertexDirection) == b.map(\.vertexDirection) && a.map(\.edgeSign) == b.map(\.edgeSign))
        expect(a[0].socolarKey != b[0].socolarKey && a.dropFirst() == b.dropFirst())
        var damaged = rest
        damaged[i] = changed
        for board in [damaged, Array(damaged.reversed())] {
            expect(Patch(board).check(missing) == .mismatch)
            let report = BoundaryAnalysis(board)
            expect(!report.moves.contains { $0.matchingPose == missing.matchingPose })
            expect(Set(missing.edges.map(\.reversed)).isSubset(of: report.blockedEdges))
            let holes = HoleSolver.holes(in: board)
            expect(holes.count == 1)
            guard case .impossible = holes[0].solve(against: board) else {
                expect(false, test: "A conflicting complete key forbids a marked fill")
                return
            }
        }
    }
}
