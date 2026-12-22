import Foundation
import PenroseCore

/// Standalone assertions also run on Macs with the command-line tools alone.
@main
final class GeometryTests {
    private var count = 0

    private func expect(_ success: Bool, test: String = #function, line: Int = #line) {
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
        for kind in Kind.allCases { suite.singleEdgeAttachments(kind) }
        suite.edgeToEdgeOnly()
        suite.nearlyCoincidentEdges()
        try suite.coordinatePersistence()
        suite.vertexOnlyContact()
        suite.checksAllNeighbors()
        suite.cartwheelFillings()
        print("Passed \(suite.count) geometry checks.")
    }

    func cyclotomicCoordinates() {
        let e = Vertex.unit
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
    func cartwheelFillings() {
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
    }
}
