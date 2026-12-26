import Foundation

public enum FillResult: Sendable {
    /// Exactly one complete physical fill, regardless of search order.
    case filled([Tile])
    /// At least two distinct complete fills have been witnessed.
    case ambiguous
    case impossible
    case inconclusive
}

public enum HoleSolver {
    /// Walk the complementary faces of a valid, edge-to-edge patch. At a
    /// vertex contact the first outgoing ray clockwise from the back ray
    /// continues the same face, even when several faces meet there.
    public static func holes(in tiles: [Tile]) -> [Hole] {
        guard let family = tiles.first?.kind.family,
              tiles.allSatisfy({ $0.kind.family == family }) else { return [] }
        return holes(in: Patch(tiles), family: family)
    }

    static func holes(in patch: Patch, family: Family) -> [Hole] {
        let order = family.order * (family.isBoyle ? 2 : 1), half = order / 2
        let boundary = patch.boundary.map(\.reversed)
        let outgoing = Dictionary(grouping: boundary, by: \.a)
        var unvisited = Set(boundary)
        var result = [Hole]()

        for start in boundary where unvisited.contains(start) {
            var e = start
            var walk = [Edge]()
            var turns = 0
            while unvisited.remove(e) != nil {
                walk.append(e)
                let back = e.direction + half
                guard let next = outgoing[e.b]?.min(by: {
                    modulo(back - $0.direction, order) < modulo(back - $1.direction, order)
                }) else { break }
                turns += modulo(next.direction - e.direction + half, order) - half
                e = next
            }
            // A simple inner rim winds +360°. Exterior walks wind clockwise.
            guard e == start, turns == order, Set(walk.map(\.a)).count == walk.count else { continue }
            // A reproducible word starts at the lowest, then leftmost vertex.
            let i = walk.indices.min { i, j in
                let delta = walk[i].a - walk[j].a
                let y = delta.side(of: 0)
                return y == 0 ? delta.side(of: 2) > 0 : y < 0
            }!
            result.append(Hole(edges: Array(walk[i...] + walk[..<i]), family: family))
        }
        return result
    }
}

public struct Hole: Sendable {
    /// Counterclockwise, with the empty side on the left.
    public let edges: [Edge]
    fileprivate let family: Family

    public var center: CGPoint {
        let sum = edges.reduce(CGPoint(x: 0, y: 0)) { value, edge in
            let p = edge.a.point
            return CGPoint(x: value.x + p.x, y: value.y + p.y)
        }
        return CGPoint(x: sum.x / CGFloat(edges.count), y: sum.y / CGFloat(edges.count))
    }

    /// P3 uses A…E for singles and a…e for doubles on successive 36° axes.
    /// An inverse traverses an arrow backwards. P2 gives length and both labels.
    /// For unmarked families each entry gives a directed edge angle.
    public var word: String {
        if !family.isPenrose {
            return edges.map { edge in
                let numerator = edge.direction * 360
                if numerator.isMultiple(of: edge.directionOrder) { return "\(numerator / edge.directionOrder)°" }
                return "\(Double(numerator) / Double(edge.directionOrder))°"
            }.joined(separator: " ")
        }
        let letters = ["A", "B", "C", "D", "E"]
        return edges.map { edge in
            if family == .kites {
                return (abs(edge.tag) == 1 ? "L" : "S") + (edge.tag > 0 ? "(T→H)" : "(H→T)")
            }
            let axis = letters[edge.direction % 5]
            return (abs(edge.tag) == 1 ? axis : axis.lowercased()) + (edge.tag > 0 ? "" : "⁻¹")
        }.joined(separator: " ")
    }

    /// Horizontal ray crossing, using exact determinants. The caller excludes
    /// boundary vertices. Partial edge contacts are forbidden by Patch.
    private func contains(_ p: Vertex) -> Bool {
        var inside = false
        for e in edges {
            let a = (e.a - p).side(of: 0), b = (e.b - p).side(of: 0)
            if (a > 0) != (b > 0), (p - e.a).side(of: e.direction) == (b > 0 ? 1 : -1) {
                inside.toggle()
            }
        }
        return inside
    }

    /// The sums m[d] of the shoelace minors in the four integer coordinates
    /// give 2 area = Σ m[d] sin(2πd/order). Translate first to keep products
    /// small even if the hole is far from the origin.
    private var inventories: [[Kind: Int]] {
        let base = edges[0].a
        var m = [Int](repeating: 0, count: 4)
        for e in edges {
            let u = (e.a - base).coefficients, v = (e.b - base).coefficients
            for i in 0..<3 {
                for j in (i + 1)..<4 {
                    m[j - i] += u[i] * v[j] - u[j] * v[i]
                }
            }
        }
        switch family {
        case .rhombs, .kites:
            // 2 area / sin(72°) = a + b/φ. Tile areas in units of sin(72°)
            // are 1 and 1/φ for P3, 1/φ and 1−1/φ for P2.
            let a = m[2] + m[3], b = m[1]
            guard a.isMultiple(of: 2), b.isMultiple(of: 2) else { return [] }
            let counts: [Kind: Int] = family == .rhombs
                ? [.thick: a / 2, .thin: b / 2]
                : [.kite: (a + b) / 2, .dart: a / 2]
            return counts.values.allSatisfy { $0 >= 0 } ? [counts] : []
        case .boyleC4, .boyleF4: return []
        case .octagonal:
            // 2 area = a + b/√2.
            let a = m[2], b = m[1] + m[3]
            guard a >= 0, b >= 0, a.isMultiple(of: 2), b.isMultiple(of: 2) else { return [] }
            return [[.octSquare: a / 2, .octRhomb: b / 2]]
        case .squareTriangle, .socolar:
            // 4 area = a + b√3. A square and two 30° rhombs have equal area.
            let a = m[1] + 2 * m[3], b = m[2]
            guard a >= 0, b >= 0 else { return [] }
            if family == .squareTriangle {
                guard a.isMultiple(of: 4) else { return [] }
                return [[.triSquare: a / 4, .triangle: b]]
            }
            guard a.isMultiple(of: 2), b.isMultiple(of: 6) else { return [] }
            // Fewest tiles first, so a size limit cannot hide a smaller fill.
            return (0...(a / 4)).reversed().map { squares in
                [.dodecSquare: squares, .dodecRhomb: a / 2 - 2 * squares, .hexagon: b / 6]
            }
        }
    }

    /// Search simple, island-free holes. Only exhaustively failed searches
    /// or impossible areas yield .impossible. The entire physical filling
    /// must be unique across all inventories, including any hidden markings.
    public func solve(against tiles: [Tile]) -> FillResult {
        guard !family.isBoyle, edges.count <= 130, tiles.allSatisfy({ $0.kind.family == family }) else {
            return .inconclusive
        }
        let board = Patch(tiles)
        guard HoleSolver.holes(in: board, family: family).contains(where: { $0.edges == edges }) else {
            return .inconclusive
        }
        let rim = Set(edges.map(\.a))
        guard !tiles.contains(where: { !rim.contains($0.origin) && contains($0.origin) }) else {
            return .inconclusive
        }

        let fixed = Set(edges)
        var budget = 500_000
        var first: [Tile]?

        // nil means this branch was exhausted. A result stops the search.
        func search(_ front: [Edge], _ fill: [Tile], _ left: [Kind: Int]) -> FillResult? {
            if Task.isCancelled { return .inconclusive }
            // Edge cancellation proves exact coverage: the oriented boundary
            // of the disjoint tile interiors equals the original polygon.
            if front.isEmpty {
                guard left.values.allSatisfy({ $0 == 0 }) else { return nil }
                // A full result must survive saving and reopening the board.
                guard fill.allSatisfy({ tile in
                    tile.origin.coefficients.allSatisfy { $0.magnitude <= 1 << 48 }
                }) else { return .inconclusive }
                if let first {
                    // Two registrations or starting corners can encode one
                    // physical marked placement. A different key still counts.
                    let same = first.count == fill.count && first.allSatisfy { t in
                        fill.contains { $0 == t || AmmannGrid.sameMarkedTile($0, t) }
                    }
                    if !same { return .ambiguous }
                } else {
                    first = fill
                }
                return nil
            }
            let sides = 4 * left.values.reduce(0, +)
                + 2 * left[.hexagon, default: 0] - left[.triangle, default: 0]
            guard front.count <= sides else { return nil }
            // P2 and P3 have pairwise constraints. For vertex stars the board
            // and the fill can jointly rule out a tile that fits each alone.
            let placed = family.isPenrose ? Patch(fill) : (fill.isEmpty ? board : Patch(tiles + fill))
            let kinds = Kind.allCases.filter { left[$0, default: 0] > 0 }
            var choices = [Tile]()
            for edge in front {
                budget -= tiles.count + fill.count + 1
                guard budget >= 0 else { return .inconclusive }
                let fits: [Tile]
                if family.isPenrose {
                    let (owner, other) = fixed.contains(edge) ? (board, placed) : (placed, board)
                    fits = kinds.flatMap { owner.placements(on: edge.reversed, kind: $0, strict: true) }
                        .filter { other.check($0) == .legal }
                } else {
                    // The brush, forcing and this branch all use the same
                    // marked fits, including new point contacts inside the hole.
                    fits = kinds.flatMap { placed.placements(on: edge.reversed, kind: $0, strict: true) }
                }
                budget -= kinds.count + fits.count
                guard budget >= 0 else { return .inconclusive }
                if choices.isEmpty || fits.count < choices.count { choices = fits }
                if choices.count < 2 { break } // Propagate forced moves first.
            }

            for tile in choices {
                var next = front
                for side in tile.edges {
                    if let i = next.firstIndex(of: side) {
                        next.remove(at: i)
                    } else {
                        next.append(side.reversed)
                    }
                }
                var remaining = left
                remaining[tile.kind, default: 0] -= 1
                if let result = search(next, fill + [tile], remaining) { return result }
            }
            return nil
        }
        for counts in inventories {
            guard counts.values.reduce(0, +) <= 64 else { return .inconclusive }
            if let result = search(edges, [], counts) { return result }
        }
        if Task.isCancelled { return .inconclusive }
        return first.map(FillResult.filled) ?? .impossible
    }
}
