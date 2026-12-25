import Foundation
import PenroseCore

extension GeometryTests {
    func checkAmmannInference() {
        expect(BoundaryAnalysis([], extrapolating: .all).moves.isEmpty)
        for family in Family.allCases {
            expect(!AmmannInference.off.supports(family))
            expect(AmmannInference.red.supports(family) == family.isBoyle)
            expect(AmmannInference.blue.supports(family) == family.isBoyle)
            expect(AmmannInference.all.supports(family) == (family.isPenrose || family.isBoyle))
        }
        let unmarked = [Tile(.octSquare)]
        let fallback = BoundaryAnalysis(unmarked, extrapolating: .all)
        expect(fallback.moves == BoundaryAnalysis(unmarked).moves)
        expect(fallback.lineMoves.isEmpty && !fallback.lineConflict)

        // Five thick rhombs. The ten exposed edges pair up around
        // five thin rhombs, all undecided by the edge arrows alone.
        let star = (0..<5).map { Tile(.thick, turn: 2 * $0) }
        expect(BoundaryAnalysis(star).moves.isEmpty)
        let grown = BoundaryAnalysis(star, extrapolating: .all)
        expect(grown.lineForcedEdges == Patch(star).boundary)
        expect(grown.lineMoves.count == 5 && grown.lineMoves == grown.moves)
        expect(grown.moves.allSatisfy { $0.kind == .thin && Patch(star).check($0) == .legal })
        expect(!grown.lineConflict && !grown.forcedConflict)

        // Two far-apart faces from a thrice-inflated star. At each of
        // the two edges below both kinds fit locally. The other face
        // constrains the choice across more than four edge lengths.
        let a = Tile(.thick, at: Vertex(2, 0, 1, -1), turn: 2)
        let b = Tile(.thick, at: Vertex(3, 2, 3, 0))
        let pair = [a, b]
        let inferred = BoundaryAnalysis(pair, extrapolating: .all)
        expect(BoundaryAnalysis(pair).moves.isEmpty)
        expect(BoundaryAnalysis([b], extrapolating: .all).moves.isEmpty)
        expect(inferred.lineForcedEdges == [b.edges[2], b.edges[3]])
        expect(inferred.lineMoves == [Tile(.thin, at: Vertex(3, 3, 3, 1), turn: 5),
                                      Tile(.thick, at: b.origin, turn: 2)])
        expect(!inferred.lineConflict && !inferred.forcedConflict)

        // Distinguish an existing contradiction, a newly blocked edge,
        // and a set of individually valid moves that disagree together.
        let seed = Tile(.thick)
        let shift = Vertex(-5, 0, -2, 0)
        let clash = BoundaryAnalysis([seed, Tile(.thick, at: shift)], extrapolating: .all)
        expect(clash.lineConflict && clash.moves.isEmpty && clash.lineBlockedEdges.isEmpty)
        let blocked = BoundaryAnalysis([seed, Tile(.thick, at: shift, turn: 5)], extrapolating: .all)
        expect(blocked.lineConflict && blocked.lineBlockedEdges.count == 4)
        expect(blocked.lineBlockedEdges == blocked.blockedEdges && blocked.moves.isEmpty)
        let second = Tile(.thick, at: Vertex(-2, 0, -2, 0), turn: 5)
        let batch = BoundaryAnalysis([seed, second], extrapolating: .all)
        expect(batch.lineConflict && !batch.forcedConflict)
        expect(batch.blockedEdges.isEmpty && !batch.lineMoves.isEmpty)

        expect(!clash.conflictSites.isEmpty)
        expect(clash.conflictSites.allSatisfy {
            if case .crossing(let a, let b, _, _, proposed: false) = $0 { return a != b }
            return false
        })
        let sites = blocked.conflictSites.compactMap { site -> Edge? in
            if case .blocked(let edge) = site { return edge }
            return nil
        }
        expect(sites == blocked.lineBlockedEdges)
        expect(batch.conflictSites.contains {
            if case .crossing(_, _, _, _, proposed: true) = $0 { return true }
            return false
        })
        let parallel = BoundaryAnalysis([seed, Tile(.thick, at: Vertex(-1, 0, 0, 0))], extrapolating: .all)
        expect(!parallel.conflictSites.isEmpty && parallel.conflictSites.allSatisfy {
            if case .crossing(_, _, let a, let b, _) = $0 { return hypot(a.x-b.x, a.y-b.y) >= 1.999 }
            return false
        })
        expect(grown.conflictSites.isEmpty)

        // A transverse dart line in the notch may pass through both
        // kite tips. The two short-edge moves remain locally forced.
        let dart = Tile(.dart)
        let notch = BoundaryAnalysis([dart], extrapolating: .all)
        expect(notch.moves == BoundaryAnalysis([dart]).moves && notch.lineMoves.isEmpty)
        expect(!notch.lineConflict && !notch.forcedConflict)
        guard let patch = try? TilingTransform.inflate.apply(to: [dart]) else {
            expect(false, test: "Inflate the dart fixture")
            return
        }
        let sun = BoundaryAnalysis(patch, extrapolating: .all)
        expect(!sun.lineConflict && sun.lineMoves.count == 4)
        expect(sun.lineMoves.allSatisfy { $0.kind == .kite })

        // Hand-labelled faces withheld from the C4/F4 reference patches.
        // The first missing pair requires different grids in the two sets.
        for family in [Family.boyleC4, .boyleF4] {
            let sample = OtherTilings.example(family)
            let partial = Array(sample.prefix(12))
            let red = BoundaryAnalysis(partial, extrapolating: .red)
            let blue = BoundaryAnalysis(partial, extrapolating: .blue)
            let expected: Set<Tile> = [sample[12], sample[17]]
            if family == .boyleC4 {
                expect(expected.isSubset(of: red.lineMoves) && expected.isDisjoint(with: blue.lineMoves))
            } else {
                expect(expected.isSubset(of: blue.lineMoves) && expected.isDisjoint(with: red.lineMoves))
            }
            let both = BoundaryAnalysis(partial, extrapolating: .all)
            expect(expected.isSubset(of: both.lineMoves))
            expect(!red.lineConflict && !blue.lineConflict && !both.lineConflict)
            let full = BoundaryAnalysis(sample, extrapolating: .all)
            expect(!full.lineConflict && !full.forcedConflict)
            expect(!full.lineMoves.isEmpty && full.blockedEdges.isEmpty)
        }

        // Make cancellation in the cyclotomic embedding visible: absolute
        // coordinates lose precision here, although all relative poses
        // are identical.
        let far = Vertex(379691800, 487537344, -1403195308, 1101870144)
        let inflate = TilingTransform.inflate
        guard let once = try? inflate.apply(to: star),
              let larger = try? inflate.apply(to: once) else {
            expect(false, test: "Inflate the star twice")
            return
        }
        let nearby = BoundaryAnalysis(larger, extrapolating: .all)
        let translated = BoundaryAnalysis(larger.map { $0.translated(by: far) }, extrapolating: .all)
        expect(!nearby.lineConflict && !translated.lineConflict)
        expect(translated.lineMoves == nearby.lineMoves.map { $0.translated(by: far) })

        // A distant second island must also preserve its own continuity,
        // regardless of the order in which the islands were placed.
        let shift2 = Vertex.near(CGPoint(x: 30_000, y: -30_000))
        let island = once.map { $0.translated(by: shift2) }
        let first = BoundaryAnalysis([once[0]] + island, extrapolating: .all)
        let last = BoundaryAnalysis(island + [once[0]], extrapolating: .all)
        expect(!first.lineConflict && !last.lineConflict)
        expect(Set(first.moves) == Set(last.moves))
        expect(Set(first.blockedEdges) == Set(last.blockedEdges))
    }
}
