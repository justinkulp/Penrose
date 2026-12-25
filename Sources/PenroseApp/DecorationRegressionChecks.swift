#if DEBUG
import AppKit
import PenroseCore

/// A broken seam must leave each tile's own bars intact. Read the paths
/// used on the canvas, including both Boyle colors and any repeated strokes.
@MainActor func checkConnectedDecorations() {
    struct Stroke: Equatable {
        let command: CGPathElementType
        let point: CGPoint?
    }

    func markings(_ tiles: [Tile]) -> [String: [Stroke]] {
        let family = tiles[0].kind.family
        let a1 = family == .octagonal || family == .socolar
        let layers = TileArt.layers(tiles, scale: 200, marks: a1, bars: true,
                                    style: TileStyle(), defects: Patch(tiles))
        var result = [String: [Stroke]]()
        for layer in layers {
            let bar = layer.id.hasPrefix("ammann-") || layer.id.hasPrefix("direction-")
            guard bar || layer.id == "arrows" || layer.id == "vertex-arrows" else { continue }
            var strokes = [Stroke]()
            layer.path.applyWithBlock { ref in
                let element = ref.pointee
                if bar {
                    precondition(element.type == (strokes.count.isMultiple(of: 2) ? .moveToPoint : .addLineToPoint))
                }
                let point = element.type == .closeSubpath ? nil : element.points[0]
                strokes.append(Stroke(command: element.type, point: point))
            }
            precondition(!strokes.isEmpty && (!bar || strokes.count.isMultiple(of: 2)))
            result[layer.id] = strokes
        }
        if tiles.count == 1 {
            if family.isBoyle {
                precondition(Set(result.keys) == ["ammann-red", "ammann-blue"])
            } else if family == .squareTriangle {
                precondition(result.values.reduce(0) { $0 + $1.count } == 2 * tiles[0].edges.count)
            } else if a1 {
                let bars = result.filter { $0.key.hasPrefix("ammann-") }.values
                let count = family == .octagonal ? 6 : (tiles[0].kind == .hexagon ? 15 : 10)
                precondition(bars.reduce(0) { $0 + $1.count } == 2 * count)
                precondition(result["arrows"] != nil && result["vertex-arrows"] != nil)
            } else {
                precondition(result.count == (family == .rhombs ? 5 : 3))
            }
        }
        return result
    }

    func checkArtwork(_ anchor: Tile, _ held: Tile) {
        let separate = markings([anchor]).merging(markings([held]), uniquingKeysWith: +)
        precondition(markings([anchor, held]) == separate, "Joining changed the markings on \(anchor) or \(held)")
    }

    // Read the two painted sides independently of the placement catalog.
    // The two CCW edge arrows should oppose one another, and the keys
    // should agree at both ends, including the hidden Socolar sectors.
    func seamMatches(_ anchor: Tile, _ other: Tile, edge: Edge) -> Bool {
        let marks = AmmannGrid(placed: [anchor, other]).decorations
        func keys(_ tile: Tile, _ piece: AmmannGrid.Decoration) -> [Vertex: OriginalArrow] {
            Dictionary(uniqueKeysWithValues: zip(tile.vertices, piece.arrows))
        }
        let a = keys(anchor, marks[0]), b = keys(other, marks[1])
        guard a[edge.a]!.edgeSign == -b[edge.b]!.edgeSign else { return false }
        for v in [edge.a, edge.b] {
            guard a[v]!.vertexDirection == b[v]!.vertexDirection, a[v]!.socolarKey == b[v]!.socolarKey else {
                return false
            }
        }
        func crossings(_ piece: AmmannGrid.Decoration) -> [[Int]] {
            var hits = [[Int]]()
            for bar in piece.segments {
                for end in [bar.a, bar.b] where edge.distance(to: end) < 1e-9 {
                    let distance = length(end - edge.a.point)
                    if distance > 1e-9 && distance < 1 - 1e-9 {
                        hits.append([bar.normal, Int((distance * 1e8).rounded())])
                    }
                }
            }
            return hits.sorted { $0.lexicographicallyPrecedes($1) }
        }
        return crossings(marks[0]) == crossings(marks[1])
    }

    func check(_ anchor: Tile, edge index: Int, legal: Tile, defect: Tile) {
        let board = Patch([anchor]), edge = anchor.edges[index]
        let cache = PreviewFitCache()
        let midpoint = (edge.a.point + edge.b.point) * 0.5
        for held in [legal, defect] {
            let label = "\(held.kind) turn \(held.turn), mirrored \(held.mirrored)"
            let valid = held == legal
            precondition(board.check(held) == (valid ? .legal : .mismatch), label)
            if !valid {
                let joined = Patch([anchor, held])
                precondition(!joined.mismatchedEdges.isEmpty || !joined.mismatchedVertices.isEmpty,
                             "Expected a broken contact on \(label)")
            }

            // Even when a different turn or face would be legal, Strict must
            // show the held mismatch so the drop handler can reject it.
            for strict in [true, false] {
                let fits = board.placements(on: edge, kind: held.kind, strict: strict)
                precondition(fits.contains(held) == (valid || !strict), label)
                for point in [held.center, midpoint] {
                    let preview = Preview(point: point, scale: 200, patch: board, kind: held.kind,
                                          turn: held.turn, mirrored: held.mirrored, strict: strict,
                                          dragging: true, free: false, fitCache: cache)
                    precondition(preview.edge != nil && preview.tile == held, "Changed drag pose at \(point) on \(label)")
                }
            }
            checkArtwork(anchor, held)
        }
    }

    // Side 3 and side 0 can both run from 1 back to 0. Only side 3
    // reverses the tag of the stationary tile's first side.
    for kind in [Kind.kite, .thick] {
        check(Tile(kind), edge: 0, legal: Tile(kind, turn: 8),
              defect: Tile(kind, at: .unit(0), turn: 5))
    }

    // Keep the footprint fixed and exchange just the two faces. The
    // central chord of the C4 obtuse corner changes its arrow.
    let down = Vertex.unit(6, order: 8)
    check(Tile(.c4Octagon, turn: 3), edge: 4,
          legal: Tile(.c4Rhomb, at: down, turn: 1, mirrored: true),
          defect: Tile(.c4Rhomb, at: down, turn: 1))
    let left = Vertex.unit(6, order: 12)
    check(Tile(.f4TriangleB), edge: 1,
          legal: Tile(.f4Dodecagon, at: left, turn: 9, mirrored: true),
          defect: Tile(.f4Dodecagon, at: left, turn: 9))

    // Independently locate the drop by translating a reversed side of
    // the held polygon. Exercise every starting corner against one cache.
    let pairs: [(Kind, Kind)] = [
        (.octSquare, .octSquare), (.octRhomb, .octRhomb),
        (.dodecSquare, .hexagon), (.dodecSquare, .dodecSquare),
        (.hexagon, .dodecSquare), (.dodecRhomb, .dodecSquare),
        (.triSquare, .triangle), (.triangle, .triSquare)
    ]
    for (kind, neighbor) in pairs {
        for direction in 0..<kind.matchingOrientationCount {
            let anchor = Tile(neighbor, turn: direction)
            let board = Patch([anchor])
            let edge = anchor.edges.first { $0.direction == direction }!
            let cache = PreviewFitCache()
            let midpoint = (edge.a.point + edge.b.point) * 0.5
            func target(_ turn: Int) -> Tile? {
                let held = Tile(kind, turn: turn)
                let side = held.edges.first { $0.b - $0.a == edge.a - edge.b }
                return side.map { held.translated(by: edge.b - $0.a) }
            }
            let center = target(edge.reversed.direction % kind.orientationCount)!.center
            for turn in 0..<kind.orientationCount {
                let expected = target(turn)
                let label = "\(kind) turn \(turn) on \(neighbor) direction \(direction)"
                if let expected {
                    // Socolar forbids consecutive squares. Parallel A–B
                    // rhombs make forbidden adjacent 45° and 135° sectors.
                    let marked = kind.family.hasA1Markings
                    let broken = (kind == .dodecSquare && neighbor == .dodecSquare) ||
                                 (kind == .octRhomb && turn % kind.matchingOrientationCount == direction) ||
                                 (marked && !seamMatches(anchor, expected, edge: edge))
                    precondition(board.check(expected) == (broken ? .mismatch : .legal), label)
                    let strict = board.placements(on: edge, kind: kind, strict: true)
                    let offered = strict.contains { marked ? AmmannGrid.sameMarkedTile($0, expected) : $0 == expected }
                    precondition(offered == !broken, label)
                    checkArtwork(anchor, expected)
                }

                // Both modes must preview the very same seam, so the
                // drop handler sees the mismatch even on the Strict board.
                for strict in [true, false] {
                    for point in [expected?.center ?? center, midpoint] {
                        let preview = Preview(point: point, scale: 200, patch: board, kind: kind,
                                              turn: turn, strict: strict, dragging: true,
                                              free: false, fitCache: cache)
                        if let expected {
                            precondition(preview.edge == edge && preview.tile == expected, label)
                        } else {
                            precondition(preview.edge == nil && preview.tile?.turn == turn, label)
                        }
                    }
                }
            }
        }
    }
    print("✓ All seven families retain drag poses and painted decorations")
}
#endif
