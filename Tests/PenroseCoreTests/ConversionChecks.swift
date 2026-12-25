import Foundation
import PenroseCore

extension GeometryTests {
    func conversionChecks() throws {
        func convert(_ tiles: [Tile]) throws -> [Tile] {
            try BoyleConversion.convert(tiles).tiles
        }

        // The eight rhombs of a rosette have one center, eight unit tips,
        // and eight outer tips. Neither hand of a cut rhomb is prescribed.
        let zero = Vertex.zero(order: 8)
        let rosette = (0..<8).map { Tile(.octRhomb, turn: $0) }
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

        let sample = OtherTilings.example(.octagonal)
        let punctured = sample.filter { !$0.vertices.contains(zero) }
        let annulus = try convert(punctured)
        let back = try convert(annulus)
        expect(HoleSolver.holes(in: annulus).count == 1)
        expect(!annulus.contains { $0.kind == .c4Octagon && $0.origin == zero })
        expect(HoleSolver.holes(in: back).first?.edges.count == 16)
        expect(Set(back.map(\.matchingPose)) == Set(punctured.map(\.matchingPose)))
        expect(Patch(annulus).mismatchedEdges.isEmpty && Patch(annulus).mismatchedVertices.isEmpty)

        // An edge mismatch is invisible to the parent shape. Recovery
        // should disclose that information loss without discarding faces.
        let wrong = [Tile(.c4Square), Tile(.c4Square, at: .unit(0, order: 8), turn: 4)]
        expect(Patch(wrong).mismatchedEdges.count == 1)
        let unmarked = try BoyleConversion.convert(wrong)
        expect(unmarked.note != nil && unmarked.tiles.count == 2)
        expect(Patch(unmarked.tiles).boundary.count == 6)
        let close = [Tile(.octSquare), Tile(.octSquare, at: .near(CGPoint(x: 1.11, y: 0), order: 8))]
        expect(Patch([close[0]]).check(close[1]) == .legal)
        let incompatible = (0..<3).map { Tile(.octSquare, turn: 2 * $0) }
        for invalid in [[], close, incompatible, [Tile(.c4Octagon)], [Tile(.triangle)],
                        [Tile(.octSquare), Tile(.hexagon)], [Tile(.octSquare), Tile(.octSquare)]] {
            expect((try? convert(invalid)) == nil)
        }
        let broken = try BoyleConversion.convert(incompatible, strict: false)
        let defects = Patch(broken.tiles)
        expect(broken.note?.contains("better fit") == true && broken.tiles.count == 11)
        expect(!defects.mismatchedEdges.isEmpty || !defects.mismatchedVertices.isEmpty)
        expect((try? BoyleConversion.convert(close, strict: false)) == nil)
        let permissive = try BoyleConversion.convert(rosette, strict: false)
        expect(permissive.tiles == cut)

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
            expect(triangles.count == 4 && pieces.count == 13)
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

        for kind in [Kind.dodecRhomb, .hexagon] {
            for k in 0..<kind.orientationCount {
                let unit = [Tile(kind, at: offset, turn: k)]
                let output = try TilingTransform.convert.apply(to: unit)
                let returned = try TilingTransform.convert.apply(to: output)
                expect(normalized(unit) == normalized(returned))
                expect(Patch(output).mismatchedEdges.isEmpty)
            }
        }
        let socolar = OtherTilings.example(.socolar)
        let hole = socolar.filter { hypot($0.center.x, $0.center.y) > 2 }
        for (tiles, total, squareCount, shieldCount, holeCount) in [
            (socolar, 340, 30, 18, 0), (hole, 321, 27, 12, 1)
        ] {
            let output = try convert(tiles)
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
        expect(small.tiles.filter { $0.kind == .dodecSquare }.count == 6)
        expect(small.tiles.filter { $0.kind == .hexagon }.count == 3)
        expect(small.tiles.filter { $0.kind == .dodecRhomb }.count == 4)
        expect((try? convert([Tile(.f4Dodecagon)])) == nil)

        // All four corners of the innermost rhomb survive deletion. There
        // is no independent F4 face to remove, so the return trip must warn.
        let rhomb = socolar.first { $0.kind == .dodecRhomb && $0.vertices.contains(.zero(order: 12)) }!
        let missing = socolar.filter { $0 != rhomb }
        let lost = try BoyleConversion.convert(missing)
        expect(lost.note?.contains("1 rhomb") == true)
        let roundTrip = try convert(lost.tiles)
        expect(normalized(roundTrip) == normalized(socolar))
    }
}
