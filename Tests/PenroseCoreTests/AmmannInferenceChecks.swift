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
        expect(nearby.precisionWarning == nil && translated.precisionWarning == nil)
        expect(!nearby.lineConflict && !translated.lineConflict)
        expect(translated.lineMoves == nearby.lineMoves.map { $0.translated(by: far) })

        // A distant second island must also preserve its own continuity,
        // regardless of the order in which the islands were placed.
        let shift2 = Vertex.near(CGPoint(x: 30_000, y: -30_000))
        let island = once.map { $0.translated(by: shift2) }
        let first = BoundaryAnalysis([once[0]] + island, extrapolating: .all)
        let last = BoundaryAnalysis(island + [once[0]], extrapolating: .all)
        expect(first.precisionWarning == nil && last.precisionWarning == nil)
        expect(!first.lineConflict && !last.lineConflict)
        expect(Set(first.moves) == Set(last.moves))
        expect(Set(first.blockedEdges) == Set(last.blockedEdges))

        checkLinePrecision()
    }

    private func checkLinePrecision() {
        func checkWithheld(_ tiles: [Tile], _ mode: AmmannInference) {
            for board in [tiles, Array(tiles.reversed())] {
                let result = BoundaryAnalysis(board, extrapolating: mode)
                expect(result.precisionWarning?.isEmpty == false && !result.canPlace)
                expect(result.moves.isEmpty && result.lineMoves.isEmpty)
                expect(result.forcedEdges.isEmpty && result.lineForcedEdges.isEmpty)
                expect(result.blockedEdges.isEmpty && result.lineBlockedEdges.isEmpty)
                expect(!result.lineConflict && !result.forcedConflict && result.conflictSites.isEmpty)
                if mode == .exterior {
                    expect(result.exterior?.cores.count == 2 && result.exterior?.rim.count == 20)
                    expect(result.exterior?.collisions.isEmpty == true)
                }
            }
        }

        // Previously reversing the two islands changed the answer from
        // three forced moves to two. The two local dart fits remain usable.
        let gap = Vertex(1 << 28, 0, 1 << 27, -9)
        let pair = [Tile(.dart), Tile(.kite, at: gap)]
        checkWithheld(pair, .all)
        let local = BoundaryAnalysis(pair)
        expect(local.precisionWarning == nil && local.canPlace)
        expect(Set(local.moves) == Set(BoundaryAnalysis([Tile(.dart)]).moves))

        // F_68 − F_69/φ is tiny. The physical gap is still 30,000,
        // even though the relative coefficients are of order 10¹⁴.
        let tiny = Vertex(72_723_460_248_141, 0, -117_669_030_460_994, 117_669_030_460_994)
        let offset = Vertex(30_000, 0, 0, 0) + tiny
        let safe = BoundaryAnalysis([Tile(.dart), Tile(.kite, at: offset)], extrapolating: .all)
        expect(safe.precisionWarning == nil && !safe.lineConflict && Set(safe.moves) == Set(local.moves))

        for mode in [AmmannInference.red, .blue, .all] {
            let f4 = Vertex(1 << 28, 0, 1 << 27, -9, order: 12)
            checkWithheld([Tile(.f4Hexagon), Tile(.f4Square, at: f4)], mode)
            let c4 = Vertex(1 << 44, 0, 1 << 43, -9, order: 8)
            checkWithheld([Tile(.c4Square), Tile(.c4Rhomb, at: c4)], mode)
        }

        // A huge shift tangent to the vertical bars is harmless when
        // shared, but can corrupt line cuts between two distant cores.
        let tangent = Vertex(0, 0, 1 << 46, 1 << 46)
        let collar = Decapod.exterior("++++++++++")
        let far = collar.map { $0.translated(by: tangent) }
        let growth = BoundaryAnalysis(far, extrapolating: .exterior)
        expect(growth.precisionWarning == nil && growth.canPlace && growth.exterior?.cores.count == 1)
        expect(growth.moves == BoundaryAnalysis(collar, extrapolating: .exterior).moves.map {
            $0.translated(by: tangent)
        })
        checkWithheld(collar + far, .exterior)
        checkWithheld([Tile(.thick), Tile(.thin, at: tangent)], .all)
    }
}
