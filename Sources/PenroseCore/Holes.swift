import Foundation

public enum FillResult: Sendable {
    case filled([Tile])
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

    fileprivate static func holes(in patch: Patch, family: Family) -> [Hole] {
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
                let back = e.direction + 5
                guard let next = outgoing[e.b]?.min(by: {
                    mod10(back - $0.direction) < mod10(back - $1.direction)
                }) else { break }
                turns += mod10(next.direction - e.direction + 5) - 5
                e = next
            }
            // A simple inner rim winds +360°. Exterior walks wind clockwise.
            guard e == start, turns == 10, Set(walk.map(\.a)).count == walk.count else { continue }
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
    public var word: String {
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

    /// Twice the area divided by sin(72°) is a + b/φ. In the integral
    /// basis, adjacent coordinate pairs have determinant sin(36°), all
    /// other pairs sin(72°). Translate first to keep products small.
    private var inventory: [Kind: Int]? {
        let base = edges[0].a
        var a = 0, b = 0
        for e in edges {
            let u = (e.a - base).coefficients, v = (e.b - base).coefficients
            for i in 0..<3 {
                for j in (i + 1)..<4 {
                    let term = u[i] * v[j] - u[j] * v[i]
                    if j == i + 1 { b += term } else { a += term }
                }
            }
        }
        guard a.isMultiple(of: 2), b.isMultiple(of: 2) else { return nil }
        // In units of sin(72°) the four areas are 1, α, α, 1−α, α = 1/φ.
        let counts: [Kind: Int] = family == .rhombs
            ? [.thick: a / 2, .thin: b / 2]
            : [.kite: (a + b) / 2, .dart: a / 2]
        return counts.values.allSatisfy { $0 >= 0 } ? counts : nil
    }

    /// Search simple, island-free holes. Only exhaustively failed searches
    /// or impossible areas yield .impossible. Limits and stale rims do not.
    public func solve(against tiles: [Tile]) -> FillResult {
        guard edges.count <= 130, tiles.allSatisfy({ $0.kind.family == family }) else {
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
        guard let counts = inventory else { return .impossible }
        guard counts.values.reduce(0, +) <= 64 else { return .inconclusive }

        let fixed = Set(edges)
        var budget = 500_000
        func search(_ front: [Edge], _ fill: [Tile], _ left: [Kind: Int]) -> FillResult {
            // Edge cancellation proves exact coverage: the oriented boundary
            // of the disjoint tile interiors equals the original polygon.
            if front.isEmpty {
                return left.values.allSatisfy { $0 == 0 } ? .filled(fill) : .impossible
            }
            guard front.count <= 4 * left.values.reduce(0, +) else { return .impossible }
            let placed = Patch(fill)
            let kinds = Kind.allCases.filter { left[$0, default: 0] > 0 }
            var choices = [Tile]()
            for edge in front {
                budget -= tiles.count + fill.count + 1
                guard budget >= 0 else { return .inconclusive }
                // Each exposed side belongs either to the original patch
                // or to a new tile. Check both sets, including vertex contacts.
                let (owner, other) = fixed.contains(edge) ? (board, placed) : (placed, board)
                choices = kinds.flatMap { owner.placements(on: edge.reversed, kind: $0, strict: true) }
                    .filter { other.check($0) == .legal }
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
                let result = search(next, fill + [tile], remaining)
                if case .impossible = result { continue }
                return result
            }
            return .impossible
        }
        return search(edges, [], counts)
    }
}
