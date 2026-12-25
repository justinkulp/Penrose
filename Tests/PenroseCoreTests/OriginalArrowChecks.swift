import Foundation
import PenroseCore

extension GeometryTests {
    func originalArrowChecks() throws {
        for family in [Family.octagonal, .socolar] {
            let sample = OtherTilings.example(family)
            let registered = AmmannGrid.preservingFit(sample)
            try checkConvertedArrows(registered, AmmannGrid(placed: registered))
            for tiles in [sample, try OtherTilings.inflate(registered)] {
                let grid = AmmannGrid(tiles)
                expect(grid.unresolvedCount == 0)
                var atVertex = [Vertex: Int]()
                var alongEdge = [Edge: Int]()
                for (tile, piece) in zip(tiles, grid.decorations) {
                    let edges = tile.edges
                    expect(edges.count == piece.arrows.count)
                    for (edge, mark) in zip(edges, piece.arrows) {
                        if let other = atVertex[edge.a] { expect(other == mark.vertexDirection) }
                        if let sign = alongEdge[edge.reversed] { expect(sign == -mark.edgeSign) }
                        atVertex[edge.a] = mark.vertexDirection
                        alongEdge[edge] = mark.edgeSign
                    }
                    let signs = piece.arrows.map(\.edgeSign)
                    if tile.kind == .octRhomb || tile.kind == .dodecRhomb {
                        expect(signs == [1,-1,1,-1])
                    } else {
                        // The two arrow runs meet at opposite corners.
                        let n = signs.count
                        expect(signs.reduce(0,+) == 0)
                        expect(signs.indices.filter { signs[$0] != signs[($0+1) % n] }.count == 2)
                    }
                    if family == .octagonal { checkKeyFragments(tile, piece.arrows) }
                }
            }

            let kind: Kind = family == .octagonal ? .octSquare : .dodecSquare
            let base = AmmannGrid([Tile(kind)]).decorations[0].arrows
            let far = Vertex(123_456_789, 4, -38, 267, order: family.order)
            for t in 0..<family.order {
                let rotated = AmmannGrid([Tile(kind, at: far, turn: t)]).decorations[0].arrows
                expect(rotated.map(\.edgeSign) == base.map(\.edgeSign))
                expect(rotated.map(\.vertexDirection) == base.map { ($0.vertexDirection + 2*t) % (2*family.order) })
            }

            let strip = (0..<8).map { Tile(kind, at: Vertex(50+$0, 0, 0, 0, order: family.order)) }
            let partial = AmmannGrid(strip + [Tile(kind)])
            expect(partial.unresolvedCount == strip.count)
            expect(partial.decorations.prefix(strip.count).allSatisfy { $0.arrows.isEmpty })
            expect(partial.decorations.last?.arrows == base)
        }

        // For the square with lower left (0,0), the sinks of the four
        // dual triangles lie at angles 105°, 315°, 45° and 135°.
        let square = AmmannGrid([Tile(.dodecSquare)]).decorations[0].arrows
        expect(square.map(\.vertexDirection) == [7,21,3,9])
        expect(square.map(\.edgeSign) == [1,1,-1,-1])
    }

    /// Compare physical arrow endpoints after trimming. Even the shortest
    /// long edge in these examples exceeds 1/4, and all cut chords are shorter.
    private func checkConvertedArrows(_ tiles: [Tile], _ grid: AmmannGrid) throws {
        var directions = [Vertex: Int]()
        var signs = [Vertex: [Vertex: Int]]()
        for (tile, piece) in zip(tiles, grid.decorations) {
            for (edge, mark) in zip(tile.edges, piece.arrows) {
                directions[edge.a] = mark.vertexDirection
                signs[edge.a, default: [:]][edge.b] = mark.edgeSign
            }
        }

        let converted = try BoyleConversion.convert(tiles).tiles
        let octagonal = tiles[0].kind.family == .octagonal
        let angle = CGFloat.pi / 12
        let dilation = sqrt((2 + sqrt(CGFloat(3))) / 3)
        func distance(_ p: CGPoint, _ q: CGPoint) -> CGFloat { hypot(p.x - q.x, p.y - q.y) }
        for tile in converted {
            if tile.kind == .c4Octagon {
                let j = directions.removeValue(forKey: tile.origin)
                expect(j.map { ($0 / 2 + 6) % 8 } == tile.turn)
                continue
            }
            let corners = tile.parentVertices
            guard octagonal || corners.count == 3 else { continue }
            func nearest(_ p: CGPoint) -> Vertex {
                corners.min { distance($0.point, p) < distance($1.point, p) }!
            }
            var heads = [Vertex: Int]()
            for (edge, arrow) in zip(tile.edges, tile.boyleArrows) {
                let a = edge.a.point, b = edge.b.point
                guard distance(a, b) > 0.25 else { continue }
                if octagonal {
                    let sign = signs[nearest(a)]?.removeValue(forKey: nearest(b))
                    expect(sign.map { 2 * $0 } == arrow.tag)
                } else {
                    expect(abs(arrow.tag) == 1)
                    heads[nearest(arrow.tag > 0 ? b : a), default: 0] += 1
                }
            }
            guard !octagonal else { continue }

            // Work in physical coordinates, independent of the residue
            // classes or corner ordering used in the two constructions.
            let sum = corners.reduce(Vertex.zero(order: 12), +).point
            let center = CGPoint(x: sum.x / 3, y: sum.y / 3)
            let match = directions.keys.first { v in
                let p = v.point
                let x = dilation * (cos(angle)*p.x - sin(angle)*p.y)
                let y = dilation * (sin(angle)*p.x + cos(angle)*p.y)
                return distance(center, CGPoint(x: x, y: y)) < 0.001
            }
            guard let match, let j = directions.removeValue(forKey: match),
                  let sink = heads.first(where: { $0.value == 2 })?.key else {
                expect(false, test: "Each Socolar vertex has a dual triangle with one sink")
                return
            }
            // The similarity rotates the key by 15°. A unit equilateral
            // triangle has circumradius 1/√3.
            let theta = CGFloat(j + 1) * angle
            let expected = CGPoint(x: center.x + cos(theta)/sqrt(3), y: center.y + sin(theta)/sqrt(3))
            expect(distance(sink.point, expected) < 0.001)
        }
        expect(directions.isEmpty)
        if octagonal { expect(signs.values.allSatisfy(\.isEmpty)) }
    }

    /// Read the assembled key radially, in 45° wedges. A + denotes a
    /// radius increasing from 1 to √2. Compare with the separate tile
    /// fragments in Lê, Local Rules, Fig. 2, including mirrored rhombs.
    private func checkKeyFragments(_ tile: Tile, _ arrows: [OriginalArrow]) {
        let key = [-1,1,1,-1,1,-1,-1,1]
        let pieces = zip(tile.edges, arrows).enumerated().map { index, pair in
            let width = tile.kind == .octSquare ? 2 : (index.isMultiple(of: 2) ? 1 : 3)
            let first = pair.0.direction - pair.1.vertexDirection/2
            return (0..<width).map { key[(first + $0 + 8) % 8] }
        }
        if tile.kind == .octSquare {
            expect(pieces.allSatisfy { $0 == [1,-1] })
        } else {
            expect(pieces[0][0] == -pieces[2][0])
            expect(pieces[1][1] == -pieces[3][1])
            for i in [1,3] { expect(pieces[i][0] == 1 && pieces[i][2] == -1) }
        }
    }
}
