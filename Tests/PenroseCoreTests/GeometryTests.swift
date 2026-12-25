import Foundation
import PenroseCore

/// Standalone assertions also run on Macs with the command-line tools alone.
@main
final class GeometryTests {
    private var count = 0

    func expect(_ success: Bool, test: String = #function, line: Int = #line) {
        guard success else {
            fputs("GeometryTests.swift:\(line): \(test) failed\n", stderr)
            exit(1)
        }
        count += 1
    }

    static func main() throws {
        let suite = GeometryTests()
        suite.cyclotomicCoordinates()
        suite.prototileWords()
        for kind in Kind.allCases where kind.family.isPenrose { suite.singleEdgeAttachments(kind) }
        suite.edgeToEdgeOnly()
        suite.nearlyCoincidentEdges()
        try suite.coordinatePersistence()
        suite.vertexOnlyContact()
        suite.checksAllNeighbors()
        suite.boundaryChecks()
        suite.checkAmmannInference()
        suite.checkExterior()
        suite.statisticsChecks()
        suite.holeChecks()
        suite.decapodChecks()
        try suite.transformations()
        try suite.conversionChecks()
        try suite.originalArrowChecks()
        try suite.cartwheelFillings()
        try suite.otherChecks()
        try suite.ammannChecks()
        try suite.ammannRotationChecks()
        try suite.fixedMarkingChecks()
        suite.newHoleChecks()
        print("Passed \(suite.count) geometry checks.")
    }

    func cyclotomicCoordinates() {
        let e = { Vertex.unit($0) }
        expect(e(0) == Vertex(1, 0, 0, 0))
        expect(e(4) == Vertex(-1, 1, -1, 1))
        expect(e(0) + e(2) + e(4) + e(6) + e(8) == .zero)
        for i in -10...10 {
            expect(e(i + 10) == e(i))
            expect(e(i) + e(i + 5) == .zero)
            let theta = Double(i) * .pi / 5
            expect(abs(e(i).point.x - cos(theta)) < 1e-12)
            expect(abs(e(i).point.y - sin(theta)) < 1e-12)
        }
        for point in [CGPoint(x: 0, y: 0), CGPoint(x: 1.21, y: -3.456), CGPoint(x: -500.51, y: 400)] {
            let v = Vertex.near(point)
            expect(hypot(v.point.x - point.x, v.point.y - point.y) < 0.003)
            expect(Vertex.near(v.point) == v)
        }
    }

    // Independent CCW edge words from direct_fillings.py. Positive P2 tags go T → H.
    func prototileWords() {
        let words: [(Kind, [Int], [Int])] = [
            (.thick, [0, 2, 5, 7], [-2, -1, 1, 2]),
            (.thin,  [0, 4, 5, 9], [-2, 1, -1, 2]),
            (.kite,  [0, 3, 4, 7], [1, -2, 2, -1]),
            (.dart,  [0, 4, 3, 7], [-1, 2, -2, 1])
        ]
        let anchor = Vertex(2, -1, 3, 4)
        for (kind, directions, tags) in words {
            for turn in 0..<10 {
                let tile = Tile(kind, at: anchor, turn: turn - 10)
                expect(tile.turn == turn)
                expect(tile == Tile(kind, turn: turn).translated(by: anchor))
                expect(tile.edges.map(\.tag) == tags)
                expect(tile.edges.map(\.a) == tile.vertices)
                var cursor = anchor
                for (i, edge) in tile.edges.enumerated() {
                    let d = (directions[i] + turn) % 10
                    expect(edge.a == cursor)
                    expect(edge.direction == d)
                    let short = kind.family == .kites && abs(tags[i]) == 2
                    let step = short ? Vertex.unit(d - 2) + Vertex.unit(d + 2) : Vertex.unit(d)
                    cursor = cursor + step
                    expect(edge.b == cursor)
                    expect(edge.reversed.tag == -tags[i])
                    expect(edge.reversed.direction == (d + 5) % 10)
                    expect(edge.reversed.reversed == edge)
                }
                expect(cursor == anchor)
            }
        }
    }

    func singleEdgeAttachments(_ kind: Kind) {
        for turn in 0..<10 {
            let seed = Tile(kind, at: Vertex(-3, 2, 1, 0), turn: turn)
            let patch = Patch([seed])
            for edge in seed.edges {
                for next in Kind.allCases where next.family == kind.family {
                    let strict = patch.placements(on: edge, kind: next, strict: true)
                    let all = patch.placements(on: edge, kind: next, strict: false)
                    // Two dart notches at one endpoint would require 432°.
                    let twoNotches = kind == .dart && next == .dart && abs(edge.tag) == 2
                    expect(strict.count == (twoNotches ? 0 : 1))
                    expect(all.count == (kind.family == .rhombs ? 4 : twoNotches ? 1 : 2))
                    expect(Set(all).count == all.count)
                    expect(all.starts(with: strict))
                    for tile in all {
                        expect(tile.kind == next)
                        expect(tile.edges.contains { $0.a == edge.b && $0.b == edge.a })
                        let matches = tile.edges.contains(edge.reversed)
                        expect(strict.contains(tile) == matches)
                        expect(patch.check(tile) == (matches ? Verdict.legal : .mismatch))
                    }
                }
            }
        }
    }

    func edgeToEdgeOnly() {
        let first = Tile(.thick)
        let patch = Patch([first])
        let alpha = Vertex.unit(-2) + Vertex.unit(2)
        expect(patch.check(first) == .blocked)
        expect(patch.check(Tile(.thick, turn: 1)) == .blocked) // overlapping sectors
        expect(patch.check(Tile(.thick, at: alpha, turn: 7)) == .blocked) // T-junction
        expect(patch.check(Tile(.thick, at: alpha, turn: 5)) == .blocked) // partial edge
        expect(patch.check(Tile(.thin, at: Vertex(-5, 1, 4, 0))) == .legal)
        expect(patch.check(Tile(.kite, at: Vertex(-5, 1, 4, 0))) == .blocked)
        let flipped = Tile(.thick, at: .unit(0), turn: 5)
        expect(patch.check(flipped) == .mismatch)
        let defect = Patch([first, flipped])
        expect(defect.boundary.count == 6)
        expect(defect.mismatchedEdges.count == 1)
        expect(defect.mismatchedVertices.isEmpty)
    }

    func nearlyCoincidentEdges() {
        // δ = α^60 ζ²,  α = 1/φ. The projection suffers catastrophic
        // cancellation, but an overlap by δ and a gap by δ are distinct.
        let delta = Vertex(0, -1_548_008_755_920, 2_504_730_781_961, -1_548_008_755_920)
        let patch = Patch([Tile(.thick)])
        let below = Tile(.thick, at: .unit(0), turn: 5)
        expect(patch.check(below.translated(by: delta)) == .blocked)
        expect(patch.check(below.translated(by: .zero - delta)) == .legal)
    }

    func coordinatePersistence() throws {
        let decoder = JSONDecoder()
        let tile = Tile(.dart, at: Vertex(-5, 2, 1, 9), turn: -22)
        let data = try JSONEncoder().encode(tile)
        let decoded = try decoder.decode(Tile.self, from: data)
        expect(decoded == tile)
        for invalid in ["[1,2,3]", "[0,0,0,0,1]", "[0,0,0,9223372036854775807]"] {
            let result = try? decoder.decode(Vertex.self, from: Data(invalid.utf8))
            expect(result == nil)
        }
    }

    func vertexOnlyContact() {
        let kite = Tile(.kite)
        let dart = Tile(.dart, turn: 4)
        expect(Patch([kite]).check(Tile(.kite, turn: 4)) == .legal)
        expect(Patch([kite]).check(dart) == .mismatch)
        let defect = Patch([kite, dart])
        expect(defect.mismatchedEdges.isEmpty)
        expect(defect.mismatchedVertices == [.zero])
    }

    func checksAllNeighbors() {
        let tile = Tile(.thick)
        let lower = Tile(.thick, turn: 8)
        let upper = Tile(.thick, turn: 2)
        let flipped = Tile(.thick, at: upper.vertices[2], turn: 7)
        let edge = lower.edges[3]
        expect(Patch([lower, upper]).check(tile) == .legal)
        let patch = Patch([lower, flipped])
        expect(patch.check(tile) == .mismatch)
        expect(patch.placements(on: edge, kind: .thick, strict: true).isEmpty)
        expect(patch.placements(on: edge, kind: .thick, strict: false).contains(tile))
    }

    // Both witnesses for ++-++--+-- were computed by an independent disk search.
    // Remove each tile and recover it via every neighboring interior edge.
    func cartwheelFillings() throws {
        let a = Vertex(-1, 0, 0, 0), b = Vertex(0, 0, 1, 0), c = Vertex(1, -1, 1, -1)
        let rhombs = [
            Tile(.thick, at: a, turn: 7), Tile(.thin, at: a, turn: 3),
            Tile(.thin, at: a, turn: 9), Tile(.thick, at: b, turn: 4),
            Tile(.thin, at: b), Tile(.thick, at: c, turn: 5),
            Tile(.thin, at: c, turn: 1), Tile(.thick, at: b, turn: 6),
            Tile(.thick, at: b, turn: 8), Tile(.thin, at: c, turn: 7)
        ]
        let d = Vertex(0, -1, 1, -1)
        let kites = [
            Tile(.dart, at: a, turn: 7), Tile(.kite, at: d, turn: 2),
            Tile(.kite, at: Vertex(-1, 0, 0, 1), turn: 8), Tile(.dart, at: b, turn: 4),
            Tile(.kite, at: Vertex(0, -1, 0, -1), turn: 1), Tile(.dart, at: c, turn: 5),
            Tile(.kite, at: d), Tile(.dart, at: b, turn: 6),
            Tile(.kite, at: Vertex(1, 0, 1, -1), turn: 4), Tile(.dart, at: b, turn: 8)
        ]
        let rim = Patch(rhombs).boundary.sorted { $0.direction < $1.direction }
        expect(rim.map(\.direction) == Array(0..<10))
        expect(rim.map(\.tag) == [1, 1, -1, 1, 1, -1, -1, 1, -1, -1])
        expect(Patch(kites).boundary.count == 14)
        for tiles in [rhombs, kites] {
            let full = Patch(tiles)
            expect(full.mismatchedEdges.isEmpty)
            expect(full.mismatchedVertices.isEmpty)
            for tile in tiles {
                let rest = Patch(tiles.filter { $0 != tile })
                expect(rest.check(tile) == .legal)
                let adjacent = rest.boundary.filter { tile.edges.contains($0.reversed) }
                expect(!adjacent.isEmpty)
                for edge in adjacent {
                    expect(rest.placements(on: edge, kind: tile.kind, strict: true) == [tile])
                }
            }
        }

        let enlarged = try image(.convert, of: rhombs)
        expect(Set(kites).isSubset(of: Set(enlarged)))
        expect(enlarged.count == 20)
        let recovered = try image(.convert, of: enlarged, covers: false)
        expect(Set(rhombs).isSubset(of: Set(recovered)))
        for source in [rhombs, kites] {
            let expanded = try image(.inflate, of: source)
            expect(expanded.count == 40)
            let reversed = try TilingTransform.inflate.apply(to: source.reversed())
            expect(Set(expanded) == Set(reversed))
        }
    }

    func transformations() throws {
        let unit = { Vertex.unit($0) }
        for i in 0..<10 {
            let v = unit(i)
            expect(v.timesPhi == unit(i - 1) + unit(i + 1))
            expect(v.overPhi == unit(i - 2) + unit(i + 2))
        }
        let shift = Vertex(2, -3, 4, 5)
        for v in [shift, Vertex(-8_000_000_033, 0, 9_000_000_000, 42)] {
            expect(v.timesPhi.overPhi == v)
            expect(v.overPhi.timesPhi == v)
            expect(v.timesPhi.timesPhi == v.timesPhi + v)
        }

        // Independently rotated using ζ⁴ = −1 + ζ − ζ² + ζ³.
        func rotate(_ v: Vertex) -> Vertex {
            let x = v.coefficients
            return Vertex(-x[3], x[0] + x[3], x[1] - x[3], x[2] + x[3])
        }
        let counts: [(Kind, Kind, Int, Int)] = [
            (.thick, .thick, 5, 2), (.thin, .thick, 4, 2),
            (.kite, .kite, 4, 2), (.dart, .kite, 3, 2)
        ]
        for (kind, larger, largeCount, smallCount) in counts {
            let seed = [Tile(kind)]
            let expanded = try image(.inflate, of: seed)
            expect(expanded.count == largeCount + smallCount)
            expect(expanded.filter { $0.kind == larger }.count == largeCount)
            let converted = kind == .kite ? [] : try image(.convert, of: seed)
            switch kind {
            case .thick:
                let tail = unit(0) + unit(2)
                expect(Set(converted) == [Tile(.dart), Tile(.kite, at: tail, turn: 4),
                                          Tile(.kite, at: tail, turn: 6)])
            case .thin:
                expect(Set(converted) == [Tile(.kite, at: unit(0), turn: 3),
                                          Tile(.kite, at: unit(4), turn: 9)])
                let recovered = try image(.convert, of: converted, covers: false)
                expect(recovered == seed)
            case .dart:
                expect(converted == [Tile(.thick)])
            case .kite:
                // A11 inverse cannot resolve an isolated kite or a Sun.
                let sun = (0..<5).map { Tile(.kite, turn: $0 * 2) }
                expect((try? TilingTransform.convert.apply(to: sun)) == nil)
            default: expect(false)
            }
            for (op, base, offset) in [(TilingTransform.convert, converted, shift),
                                       (.inflate, expanded, shift.timesPhi)] {
                var rotated = base
                for t in 0..<10 {
                    let original = [Tile(kind, at: shift, turn: t)]
                    if base.isEmpty {
                        expect((try? op.apply(to: original)) == nil)
                        continue
                    }
                    let actual = try op.apply(to: original)
                    expect(Set(actual) == Set(rotated.map { $0.translated(by: offset) }))
                    rotated = rotated.map { Tile($0.kind, at: rotate($0.origin), turn: $0.turn + 1) }
                }
            }
        }

        // Strictly legal fragments can still collide when their exposed
        // halves are completed. Neither operation should return a partial tiling.
        let close = [Tile(.thin), Tile(.thin, at: unit(1))]
        let joined = [Tile(.thin), Tile(.thin, at: Vertex(1, 0, 0, 1), turn: 4)]
        for pair in [close, joined] { expect(Patch([pair[0]]).check(pair[1]) == .legal) }
        expect(Patch(joined).boundary.count == 6)
        for op in [TilingTransform.convert, .inflate] {
            for invalid in [[], close, joined, [Tile(.thick), Tile(.thick, at: unit(0), turn: 5)],
                            [Tile(.kite), Tile(.dart, turn: 4)], [Tile(.kite), Tile(.thin)]] {
                expect((try? op.apply(to: invalid)) == nil)
            }
        }
    }

    // Triangle clipping checks coverage independently of the substitution.
    // Large output area alone would miss gaps offset by a completed rim.
    private typealias Point = SIMD2<Double>
    private func image(_ operation: TilingTransform, of tiles: [Tile], covers: Bool = true) throws -> [Tile] {
        let result = try operation.apply(to: tiles)
        let inflate = operation == .inflate
        let scale = inflate ? (1 + sqrt(5.0)) / 2 : 1.0
        for (i, tile) in result.enumerated() {
            expect((tile.kind.family == tiles[0].kind.family) == inflate)
            expect(Patch(Array(result.prefix(i))).check(tile) == .legal)
        }
        guard covers else { return result } // A11 inverse omits ambiguous boundary halves.
        func triangles(_ tile: Tile, _ factor: Double) -> [[Point]] {
            let v = tile.vertices.map { Point($0.point.x, $0.point.y) * factor }
            return [[v[0], v[1], v[2]], [v[0], v[2], v[3]]]
        }
        func cross(_ a: Point, _ b: Point) -> Double { a.x * b.y - a.y * b.x }
        func area(_ p: [Point]) -> Double {
            guard p.count >= 3 else { return 0 }
            return (1..<(p.count - 1)).reduce(0) {
                $0 + cross(p[$1] - p[0], p[$1 + 1] - p[0]) / 2
            }
        }
        func intersection(_ a: [Point], _ b: [Point]) -> Double {
            var polygon = a
            for i in 0..<3 {
                guard let last = polygon.last else { return 0 }
                let side = b[(i + 1) % 3] - b[i]
                var clipped: [Point] = []
                var p = last
                for q in polygon {
                    let x = cross(side, p - b[i]), y = cross(side, q - b[i])
                    if (x < 0) != (y < 0) { clipped.append(p + (q - p) * (x / (x - y))) }
                    if y >= 0 { clipped.append(q) }
                    p = q
                }
                polygon = clipped
            }
            return area(polygon)
        }
        let cover = result.flatMap { triangles($0, 1) }
        for part in tiles.flatMap({ triangles($0, scale) }) {
            let sum = cover.reduce(0) { $0 + intersection(part, $1) }
            expect(abs(area(part) - sum) < 1e-9)
        }
        return result
    }
}
