import Foundation
import PenroseCore

extension GeometryTests {
    func conversionChecks() throws {
        func convert(_ tiles: [Tile]) throws -> [Tile] {
            try BoyleConversion.convert(tiles).tiles
        }

        // Eight free copies disagree on the central key. A generated
        // rosette with fixed, compatible keys has a unique C4 image.
        let zero = Vertex.zero(order: 8)
        let raw = (0..<8).map { Tile(.octRhomb, turn: $0) }
        expect((try? BoyleConversion.convert(raw)) == nil)
        expect((try? BoyleConversion.convert(raw, strict: false)) == nil)
        let rosette = AmmannGrid.preservingFit(raw)
        let cut = try convert(rosette)
        expect(cut.filter { $0.kind == .c4Rhomb }.count == 8)
        let centers = Set(cut.filter { $0.kind == .c4Octagon }.map(\.origin))
        var expected = Set([zero])
        for i in 0..<8 {
            let tip = Vertex.unit(i, order: 8)
            expected.insert(tip)
            expected.insert(tip + .unit(i + 1, order: 8))
        }
        expect(centers == expected && cut.count == 25)
        expect(Patch(cut).mismatchedEdges.isEmpty && Patch(cut).mismatchedVertices.isEmpty)
        let recovered = try convert(cut)
        expect(Set(recovered.map(\.matchingPose)) == Set(rosette.map(\.matchingPose)))

        // The isolated square can keep any of its four starting corners.
        let shift = Vertex(1, -3, 2, 5, order: 8)
        for turn in 0..<8 {
            let square = Tile(.octSquare, at: shift, turn: turn)
            let marked = try BoyleConversion.convert([square])
            expect(marked.note != nil && marked.tiles.count == 5)
            let back = try convert(marked.tiles)
            expect(back == [square])
        }

        let sample = AmmannGrid.preservingFit(OtherTilings.example(.octagonal))
        let punctured = sample.filter { !$0.vertices.contains(zero) }
        let annulus = try convert(punctured)
        let back = try convert(annulus)
        expect(HoleSolver.holes(in: annulus).count == 1)
        expect(!annulus.contains { $0.kind == .c4Octagon && $0.origin == zero })
        expect(HoleSolver.holes(in: back).first?.edges.count == 16)
        expect(Set(back.map(\.matchingPose)) == Set(punctured.map(\.matchingPose)))
        expect(Patch(annulus).mismatchedEdges.isEmpty && Patch(annulus).mismatchedVertices.isEmpty)

        // Broken source signs must not become a newly guessed decoration.
        let wrong = [Tile(.c4Square), Tile(.c4Square, at: .unit(0, order: 8), turn: 4)]
        expect(Patch(wrong).mismatchedEdges.count == 1)
        expect((try? convert(wrong)) == nil)
        expect((try? BoyleConversion.convert(wrong, strict: false)) == nil)
        let close = [Tile(.octSquare), Tile(.octSquare, at: .near(CGPoint(x: 1.11, y: 0), order: 8))]
        expect(Patch([close[0]]).check(close[1]) == .legal)
        let incompatible = (0..<3).map { Tile(.octSquare, turn: 2 * $0) }
        for invalid in [[], close, incompatible, [Tile(.c4Octagon)], [Tile(.triangle)],
                        [Tile(.octSquare), Tile(.hexagon)], [Tile(.octSquare), Tile(.octSquare)]] {
            expect((try? convert(invalid)) == nil)
        }
        expect((try? BoyleConversion.convert(incompatible, strict: false)) == nil)
        expect((try? BoyleConversion.convert(close, strict: false)) == nil)
        let permissive = try BoyleConversion.convert(rosette, strict: false)
        expect(permissive.tiles == cut)

        // Unique missing octagon at an interior contact. All seven cases
        // of changed keys in the old preview had unchanged A1 bars.
        let whole = try convert(sample)
        let missingCenter = whole.filter { $0.kind != .c4Octagon || $0.origin != zero }
        let repaired = try BoyleConversion.convert(missingCenter)
        expect(repaired.warning != nil && repaired.omitted.isEmpty)
        expect(repaired.tiles.count == sample.count)
        for t in sample {
            expect(repaired.tiles.contains { AmmannGrid.sameMarkedTile(t, $0) })
        }
        let crop = OtherTilings.example(.boyleC4)
        let determined = try BoyleConversion.convert(crop)
        let reversed = try BoyleConversion.convert(crop.reversed())
        // Independent enumeration of all 8,748 hub combinations leaves
        // 24 marked witnesses agreeing on 20 of 25 native faces.
        expect(determined.tiles.count == 20 && determined.omitted.count == 5)
        expect(determined.warning?.contains("multiple") == true)
        expect(Set(determined.tiles) == Set(reversed.tiles))
        expect(Patch(determined.tiles).mismatchedVertices.isEmpty)
        let one = Tile(.c4Rhomb)
        let rim = [one] + zip(one.parentVertices, [2,6,4]).map { Tile(.c4Octagon, at: $0, turn: $1) }
        let resolved = try BoyleConversion.convert(rim)
        let filled = try convert(rim + [Tile(.c4Octagon, at: one.parentVertices[3], turn: 7)])
        expect(resolved.warning != nil && resolved.tiles == filled)
        expect((try? convert([Tile(.c4Square)])) == nil)

        // F4 triangle centroids at adjacent Socolar vertices are related
        // by the similarity (1 + ζ)/√3. The four centroids around a cut
        // square therefore span the diagonals of its Socolar square.
        let offset = Vertex(4, -2, 1, 0, order: 12)
        for k in 0..<12 {
            let tile = Tile(.dodecSquare, at: offset, turn: k)
            let pieces = try convert([tile])
            let squares = pieces.filter { $0.kind == .f4Square }
            expect(squares.count == 1 && squares[0].turn % 3 == (k + 2) % 3)
            let triangles = pieces.filter { $0.kind == .f4TriangleA || $0.kind == .f4TriangleB }
            expect(triangles.count == 4 && pieces.count == 11)
            // Four adjacent centroid distances and two diagonals.
            let sums = triangles.map { $0.parentVertices.reduce(.zero(order: 12), +) }
            var lengths = [CGFloat]()
            for i in sums.indices {
                for j in 0..<i {
                    let d = (sums[i] - sums[j]).point
                    lengths.append((d.x*d.x + d.y*d.y)/9)
                }
            }
            for (i, length) in lengths.sorted().enumerated() {
                let target = (2 + sqrt(CGFloat(3))) / 3 * (i < 4 ? 1 : 2)
                expect(abs(length - target) < 1e-10)
            }
        }

        // A finite patch has no preferred lattice origin after transporting
        // it between the two scales. Compare the exact footprints up to shift.
        func normalized(_ patch: [Tile]) -> Set<Tile> {
            let shapes = patch.map(\.matchingPose)
            let first = shapes.map(\.origin).min {
                $0.coefficients.lexicographicallyPrecedes($1.coefficients)
            }!
            return Set(shapes.map { $0.translated(by: .zero(order: 12) - first) })
        }

        // Two unoccupied sectors at the rim admit genuine choices. No
        // implicit first solution, including for a singleton hexagon.
        for kind in [Kind.dodecRhomb, .hexagon] {
            for k in 0..<kind.orientationCount {
                let unit = [Tile(kind, at: offset, turn: k)]
                let preview = try BoyleConversion.convert(unit)
                expect(preview.warning?.contains("multiple") == true)
                expect((try? TilingTransform.convert.apply(to: unit)) == nil)
                expect(Patch(preview.tiles).mismatchedEdges.isEmpty)
                if kind == .hexagon {
                    let returned = try convert(preview.tiles)
                    expect(normalized(unit) == normalized(returned))
                } else {
                    expect(preview.omitted == unit)
                    expect((try? convert(preview.tiles)) == nil)
                }
            }
        }
        let socolar = AmmannGrid.preservingFit(OtherTilings.example(.socolar))
        let hole = socolar.filter { hypot($0.center.x, $0.center.y) > 2 }
        for (tiles, total, squareCount, shieldCount, holeCount) in [
            (socolar, 316, 30, 18, 0), (hole, 288, 27, 12, 1)
        ] {
            let preview = try BoyleConversion.convert(tiles)
            expect(preview.warning?.contains("multiple") == true && preview.omitted.isEmpty)
            let output = preview.tiles
            expect(output.count == total)
            expect(output.filter { $0.kind == .f4Square }.count == squareCount)
            expect(output.filter { $0.kind == .f4Hexagon }.count == shieldCount)
            expect(output.filter { $0.kind == .f4TriangleA || $0.kind == .f4TriangleB }.count ==
                   Set(tiles.flatMap(\.vertices)).count)
            let board = Patch(output)
            expect(board.mismatchedEdges.isEmpty && board.mismatchedVertices.isEmpty)
            expect(HoleSolver.holes(in: output).count == holeCount)
            let restored = try convert(output)
            expect(normalized(restored) == normalized(tiles))
            expect(HoleSolver.holes(in: restored).count == holeCount)
        }

        // The small hand-entered F4 example contains one unsupported
        // triangle pair on the rim. It cannot determine a complete rhomb.
        let small = try BoyleConversion.convert(OtherTilings.example(.boyleF4))
        expect(small.note?.contains("dodecagons") == true)
        expect(small.tiles.filter { $0.kind == .dodecSquare }.count == 2)
        expect(small.tiles.filter { $0.kind == .hexagon }.count == 0)
        expect(small.tiles.filter { $0.kind == .dodecRhomb }.count == 4)
        expect((try? convert([Tile(.f4Dodecagon)])) == nil)

        // Two printed plates need independent sector and key storage. A
        // single legacy registration cannot hold these particular claims.
        let plates: [(Kind, [Int], [Int])] = [
            (.dodecSquare, [-1,-1,1,1], [6,5,10,3]),
            (.hexagon, [-1,-1,-1,1,1,1], [3,10,7,2,9,6])
        ]
        for (kind, signs, keys) in plates {
            guard let plate = Tile.socolarFace(on: Tile(kind), signs: signs, keys: keys) else {
                expect(false, test: "Encode all printed sectors")
                return
            }
            expect(plate.hasExplicitSocolarMarks)
            let preview = try BoyleConversion.convert([plate])
            expect(preview.warning != nil && preview.omitted.isEmpty)
            let reverse = try BoyleConversion.convert(preview.tiles.reversed())
            let expected = plate.translated(by: preview.shift)
            expect(reverse.tiles.count == 1 && AmmannGrid.sameMarkedTile(expected, reverse.tiles[0]))
            expect(reverse.omitted.isEmpty)
            let n = preview.tiles.count
            expect(reverse.note?.contains("recover \(n) of \(n) F4 pieces") == true)
        }

        // All four corners of the innermost rhomb survive deletion. There
        // is no independent F4 face to remove, so the return trip must warn.
        let rhomb = socolar.first { $0.kind == .dodecRhomb && $0.vertices.contains(.zero(order: 12)) }!
        let missing = socolar.filter { $0 != rhomb }
        let lost = try BoyleConversion.convert(missing)
        expect(lost.warning != nil)
        expect(lost.note?.contains("add 1") == true)
        let roundTrip = try convert(lost.tiles)
        expect(normalized(roundTrip) == normalized(socolar))

        // Equal orientation and identical marks on each component are
        // insufficient. One translation must align the entire patch.
        for distance in [9, 10] {
            let islands = [Tile(.dodecSquare), Tile(.dodecSquare, at: Vertex(distance, 0, 0, 0, order: 12))]
            if distance == 10 {
                expect((try? convert(islands)) == nil)
            } else {
                let f4 = try BoyleConversion.convert(islands)
                let restored = try convert(f4.tiles)
                expect(normalized(islands) == normalized(restored))
            }
        }

        // All 52 decorated turns, including opposite rhomb tips whose
        // line segments agree but whose vertex directions can differ.
        for kind in [Kind.octSquare, .octRhomb, .dodecSquare, .dodecRhomb, .hexagon] {
            let origin = Vertex(3, -2, 1, 4, order: kind.family.order)
            for turn in 0..<kind.family.order {
                try checkMarkedRoundTrip([Tile(kind, at: origin, turn: turn)])
            }
        }
        for patch in [sample, socolar] {
            let registered = patch
            try checkMarkedRoundTrip(registered)
            // A small piece cut from a larger registered patch needs keys
            // that cannot always be recovered by fitting its outline alone.
            // Rotate the saved artwork together with each tile.
            for step in 0..<patch[0].kind.family.order {
                let rotated = registered.prefix(5).map { tile in
                    Tile(tile.kind, at: tile.origin.rotated(by: step), turn: tile.turn + step)
                        .carryingMarkings(of: tile)
                }
                try checkMarkedRoundTrip(rotated)
            }
        }
    }

    private func checkMarkedRoundTrip(_ source: [Tile]) throws {
        let name = "\(source[0].kind) turn \(source[0].turn), \(source.count) tiles"
        let forward = try BoyleConversion.convert(source)
        if source.count == 1 && source[0].kind == .dodecRhomb {
            expect(forward.omitted == source && forward.warning != nil)
            return
        }
        let back = try BoyleConversion.convert(forward.tiles)
        expect(forward.omitted.isEmpty, test: "Forward conversion of \(name)")
        expect(back.omitted.isEmpty, test: "Inverse conversion of \(name)")
        if source[0].kind.family == .octagonal {
            expect(forward.warning == nil && back.warning == nil)
        } else {
            expect(forward.warning != nil && back.warning != nil)
        }
        if source.count > 1 {
            let replay = try BoyleConversion.convert(back.tiles)
            let reordered = try BoyleConversion.convert(Array(source.reversed()))
            let inverse = try BoyleConversion.convert(Array(forward.tiles.reversed()))
            expect(reordered.warning == forward.warning && inverse.warning == back.warning, test: "Reverse order preserves verification of \(name)")
            expect(Set(inverse.tiles) == Set(back.tiles), test: "Reverse order preserves every A1 registration of \(name)")
            expect(Set(replay.tiles) == Set(forward.tiles), test: "Both Boyle layers survive a return trip")
            expect(Set(reordered.tiles) == Set(forward.tiles), test: "Reordering the same sample keeps both layers")
        }
        let seams = Patch(forward.tiles)
        expect(seams.mismatchedEdges.isEmpty && seams.mismatchedVertices.isEmpty, test: name)
        expect(back.tiles.count == source.count, test: name)

        // Remove a single translation for the entire board. Match faces by
        // exact corners, independent of the chosen first corner or tile order.
        func anchor(_ tiles: [Tile]) -> Vertex {
            tiles.flatMap(\.vertices).min {
                $0.coefficients.lexicographicallyPrecedes($1.coefficients)
            }!
        }
        let shift = anchor(source) - anchor(back.tiles)
        let aligned = back.tiles.map { $0.translated(by: shift) }
        var lookup = Dictionary(uniqueKeysWithValues: source.indices.map { (Set(source[$0].vertices), $0) })
        let before = AmmannGrid(placed: source).decorations
        let after = AmmannGrid(placed: aligned).decorations
        func near(_ p: CGPoint, _ q: CGPoint) -> Bool { hypot(p.x - q.x, p.y - q.y) < 1e-8 }
        for (tile, actual) in zip(aligned, after) {
            guard let i = lookup.removeValue(forKey: Set(tile.vertices)) else {
                expect(false, test: "Unexpected footprint in \(name)")
                return
            }
            let expected = before[i]
            expect(tile.kind == source[i].kind, test: name)
            expect(expected.arrows.count == source[i].edges.count && actual.arrows.count == tile.edges.count)
            // The CCW edge fixes both the arrow along it and the key at its start.
            let marks = Dictionary(uniqueKeysWithValues: zip(source[i].edges, expected.arrows))
            for (edge, arrow) in zip(tile.edges, actual.arrows) {
                expect(marks[edge] == arrow, test: "Arrows on face \(i) of \(name)")
            }

            // Clipping can reverse a segment or change the enumeration order.
            var unused = actual.segments
            expect(!expected.segments.isEmpty && unused.count == expected.segments.count, test: name)
            for line in expected.segments {
                guard let j = unused.firstIndex(where: {
                    $0.normal == line.normal &&
                    ((near($0.a, line.a) && near($0.b, line.b)) ||
                     (near($0.a, line.b) && near($0.b, line.a)))
                }) else {
                    expect(false, test: "A1 endpoints on face \(i) of \(name)")
                    return
                }
                unused.remove(at: j)
            }
        }
        expect(lookup.isEmpty, test: name)
    }
}
