import Foundation
import PenroseCore

extension GeometryTests {
    func boyleChecks(_ family: Family) throws {
        // Polygonal rows of the two reference sheets. The C4 face counts
        // include the four red bars coincident with long boundary edges.
        let inventory: [Kind: (edges: Int, red: Int, blue: Int)] = [
            .c4Square: (12, 8, 8), .c4Rhomb: (12, 8, 8), .c4Octagon: (8, 4, 4),
            .f4Square: (16, 10, 14), .f4TriangleA: (9, 6, 6), .f4TriangleB: (9, 6, 7),
            .f4Hexagon: (30, 18, 24), .f4Dodecagon: (12, 6, 6)
        ]
        let n = family.order
        let kinds = Kind.allCases.filter { $0.family == family }
        let shift = Vertex(2, -1, 4, -2, order: n)
        for kind in kinds {
            let expected = inventory[kind]!
            let seed = Tile(kind)
            let lines = seed.boyleLines
            expect(seed.edges.count == expected.edges)
            expect(lines.filter(\.isRed).count == expected.red, test: "Red bars on \(kind)")
            expect(lines.filter { !$0.isRed }.count == expected.blue, test: "Blue bars on \(kind)")
            // Boyle & Steinhardt §VI. The two direction stars differ
            // by π/n. In the shield coordinates the red star is rotated.
            for mirrored in kind.canMirror ? [false, true] : [false] {
                for line in Tile(kind, mirrored: mirrored).boyleLines {
                    let angle = atan2(line.b.y - line.a.y, line.b.x - line.a.x)
                    let halfStep = line.isRed == (family == .boyleC4) ? 0.0 : 0.5
                    let index = angle * CGFloat(n) / (2 * .pi) - halfStep
                    // The C4 corner cuts approximate the ideal radius on the lattice.
                    expect(abs(index - index.rounded()) < 1e-4, test: "Line direction on \(kind)")
                }
            }
            expect(kind.orientationCount == n)
            expect(Tile(kind, turn: n) == seed)
            for turn in 0..<n {
                let tile = Tile(kind, at: shift, turn: turn)
                expect(tile.turn == turn)
                let data = try JSONEncoder().encode(tile)
                let copy = try JSONDecoder().decode(Tile.self, from: data)
                expect(copy == tile)
                let edges = tile.edges
                expect(Set(edges.map(\.a)).count == expected.edges)
                for (i, edge) in edges.enumerated() {
                    expect(edge.b == edges[(i + 1) % edges.count].a)
                    expect(edge.reversed.reversed == edge && edge.directionOrder == 2*n)
                    let v = (edge.b - edge.a).point
                    let angle = CGFloat(edge.direction) * .pi / CGFloat(n)
                    expect(abs(v.x*sin(angle) - v.y*cos(angle)) < 1e-8)
                    expect(v.x*cos(angle) + v.y*sin(angle) > 0)
                }
                // Both patterns must rotate with the piece even when its
                // unmarked footprint repeats. Compare in the translated frame.
                let angle = CGFloat(turn) * 2 * .pi / CGFloat(n)
                func follows(_ p: CGPoint, _ q: CGPoint) -> Bool {
                    let x = p.x*cos(angle) - p.y*sin(angle) + shift.point.x
                    let y = p.x*sin(angle) + p.y*cos(angle) + shift.point.y
                    return hypot(q.x - x, q.y - y) < 1e-8
                }
                let moved = tile.boyleLines
                expect(moved.count == lines.count)
                for (a, b) in zip(lines, moved) {
                    expect(a.isRed == b.isRed && follows(a.a, b.a) && follows(a.b, b.b))
                }
            }

            let patch = Patch([seed])
            expect(patch.check(seed) == .blocked)
            for edge in seed.edges {
                let strict = kinds.flatMap { patch.placements(on: edge, kind: $0, strict: true) }
                let loose = kinds.flatMap { patch.placements(on: edge, kind: $0, strict: false) }
                expect(!strict.isEmpty, test: "No continuation on \(kind), direction \(edge.direction)")
                expect(Set(loose).count == loose.count && Set(strict).count == strict.count)
                expect(Set(strict) == Set(loose.filter { patch.check($0) == .legal }))
                for fit in loose {
                    expect(fit.edges.contains(edge.reversed))
                    let verdict = patch.check(fit)
                    expect(verdict != .blocked && Patch([fit]).check(seed) == verdict)
                    if edge.direction % 2 == 1 {
                        expect(seed.parentVertices.isEmpty != fit.parentVertices.isEmpty)
                    }
                }
            }
        }

        let square = Tile(family == .boyleC4 ? .c4Square : .f4Square)
        let hub: Kind = family == .boyleC4 ? .c4Octagon : .f4Dodecagon
        let board = Patch([square])
        expect(board.check(Tile(hub, at: .near(square.center, order: n))) == .blocked)
        let down = Vertex.unit(3*n/4, order: n)
        let offset = Vertex.near(CGPoint(x: 0.05, y: 0), order: n)
        expect(board.check(Tile(square.kind, at: down + offset)) == .blocked, test: "Partial contact")
        arrowChecks(family, kinds)
        if family == .boyleC4 {
            // Both squares below have the same blue octagram. A half-turn
            // puts the red transverse bar on the wrong side of the midpoint.
            let aligned = Tile(.c4Square, at: down)
            let flipped = Tile(.c4Square, at: .unit(0, order: 8), turn: 4)
            expect(Set(aligned.vertices) == Set(flipped.vertices))
            expect(board.check(aligned) == .legal)
            expect(board.check(flipped) == .mismatch)
            expect(Patch([square, flipped]).mismatchedEdges == [square.edges[0]])
        } else {
            try vertexReflectionChecks()
            // Top left of a downward triangle. B's extra horizontal blue
            // bar continues only through the flipped vertex in this pose.
            let a = Tile(.f4TriangleA), b = Tile(.f4TriangleB)
            let corner = Vertex.unit(6, order: 12)
            let left = Tile(.f4Dodecagon, at: corner, turn: 9)
            let right = Tile(.f4Dodecagon, at: corner, turn: 9, mirrored: true)
            expect(a.vertices == b.vertices && left.vertices == right.vertices)
            expect(Patch([a]).check(left) == .legal)
            expect(Patch([b]).check(right) == .legal)
            expect(Patch([a]).check(right) == .mismatch)
            expect(Patch([b]).check(left) == .mismatch)
            expect(Patch([b, left]).mismatchedEdges == [b.edges[1]])
            // The open-edge crossings agree here, yet a red ray stops at
            // the joint between two consecutive chords.
            let broken = Tile(.f4Dodecagon, at: corner, turn: 4)
            expect(Patch([b]).check(broken) == .mismatch)
            let defect = Patch([b, broken])
            expect(defect.mismatchedEdges.isEmpty && defect.mismatchedVertices == [b.vertices[2]])
        }

        let sample = OtherTilings.example(family)
        expect(Set(sample.map(\.kind)) == Set(kinds), test: "Representative patch \(family)")
        let full = Patch(sample)
        expect(full.mismatchedEdges.isEmpty && full.mismatchedVertices.isEmpty)
        for (i, tile) in sample.enumerated() {
            expect(Patch(Array(sample.prefix(i))).check(tile) == .legal,
                   test: "Sample \(family), piece \(i) must fit without overlap")
        }
    }

    private func vertexReflectionChecks() throws {
        let center = Vertex(2, -1, 4, -2, order: 12)
        for turn in 0..<12 {
            let front = Tile(.f4Dodecagon, at: center, turn: turn)
            let back = Tile(.f4Dodecagon, at: center, turn: turn, mirrored: true)
            expect(front.edges == back.edges && front != back)

            // Reflect physical points across the turned tile's vertical
            // axis, independently of edge indexing and offset tables.
            let angle = CGFloat(turn) * .pi / 6
            let nx = cos(angle), ny = sin(angle)
            func reflected(_ p: CGPoint, _ q: CGPoint) -> Bool {
                let d = (p.x - center.point.x) * nx + (p.y - center.point.y) * ny
                return hypot(p.x - 2*d*nx - q.x, p.y - 2*d*ny - q.y) < 1e-8
            }
            let marks = zip(back.edges, back.boyleArrows)
            for (edge, arrow) in zip(front.edges, front.boyleArrows) {
                expect(marks.contains { other, mark in
                    mark.ink == arrow.ink && mark.tag == -arrow.tag &&
                    reflected(edge.a.point, other.b.point) && reflected(edge.b.point, other.a.point)
                })
            }
            let bars = back.boyleLines
            expect(bars.count == 12)
            for line in front.boyleLines {
                expect(bars.contains {
                    line.isRed == $0.isRed &&
                    ((reflected(line.a, $0.a) && reflected(line.b, $0.b)) ||
                     (reflected(line.a, $0.b) && reflected(line.b, $0.a)))
                })
            }

            let legacy = #"{"kind":"f4DodecagonB","origin":[2,-1,4,-2,12],"turn":\#(turn)}"#
            let decoded = try JSONDecoder().decode(Tile.self, from: Data(legacy.utf8))
            expect(decoded == back)
            let saved = try JSONEncoder().encode(back)
            let object = try JSONSerialization.jsonObject(with: saved) as? [String: Any]
            expect(object?["kind"] as? String == "f4DodecagonB" && object?["mirrored"] == nil)
            let reopened = try JSONDecoder().decode(Tile.self, from: saved)
            expect(reopened == back)
        }
    }

    private func arrowChecks(_ family: Family, _ kinds: [Kind]) {
        // Fix the first piece at turn zero. The neighbor still ranges over
        // all relative rotations and both hands of each asymmetric piece.
        var contacts = 0, legal = 0
        let seeds = kinds.map { Tile($0) } + kinds.filter(\.canMirror).map { Tile($0, mirrored: true) }
        for seed in seeds {
            let board = Patch([seed])
            let edges = seed.edges, arrows = seed.boyleArrows
            expect(arrows.count == edges.count)
            var fits = Set<Tile>()
            for (edge, arrow) in zip(edges, arrows) {
                let long = edge.direction.isMultiple(of: 2)
                if family == .boyleC4 {
                    expect(arrow.ink == .black && abs(arrow.tag) == (long ? 2 : 1))
                } else {
                    expect(long ? arrow.ink == .black && abs(arrow.tag) == 1
                                : arrow.ink != .black && abs(arrow.tag) <= 1)
                }
                for kind in kinds {
                    fits.formUnion(board.placements(on: edge, kind: kind, strict: false))
                }
            }
            // A face can share up to three C4 or five F4 chords with a vertex tile.
            // Count the fit once, checking all of those arrows together.
            let tags = Dictionary(uniqueKeysWithValues: zip(edges, arrows))
            for fit in fits {
                let shared = zip(fit.edges, fit.boyleArrows).compactMap { edge, arrow in
                    tags[edge.reversed].map { $0.ink == arrow.ink && $0.tag == -arrow.tag }
                }
                let agrees = !shared.isEmpty && !shared.contains(false)
                let strict = board.check(fit) == .legal
                expect(agrees == strict, test: "\(family) arrows and lines disagree for \(seed), \(fit)")
                contacts += 1
                if strict { legal += 1 }
            }
        }
        if family == .boyleC4 {
            expect(contacts == 336 && legal == 136)
        } else {
            expect(contacts == 2560 && legal == 620)
        }
    }
}
