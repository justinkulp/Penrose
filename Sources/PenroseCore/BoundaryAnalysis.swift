import Foundation

/// One pass over a patch's exposed edges, including boundaries of holes.
/// "Forced" means only one locally legal attachment, without lookahead.
public struct BoundaryAnalysis: Sendable {
    public let forcedEdges: [Edge]
    public let blockedEdges: [Edge]
    /// Distinct forced tiles, in order of first encounter on Patch.boundary.
    public let moves: [Tile]
    /// Two different forced tiles cannot coexist, even though each fits alone.
    public let forcedConflict: Bool

    public init(_ tiles: [Tile]) {
        let patch = Patch(tiles)
        let kinds = Kind.allCases.filter { $0.family == tiles.first?.kind.family }
        let index = tiles.count > 64 ? Neighborhoods(tiles) : nil
        var forced = [Edge]()
        var blocked = [Edge]()
        var unique = [Tile]()
        var seen = Set<Tile>()

        for edge in patch.boundary {
            let nearby = index?.patch(near: edge.a.point) ?? patch
            let choices = kinds.flatMap { nearby.placements(on: edge, kind: $0, strict: true) }
            if choices.isEmpty {
                blocked.append(edge)
            } else if choices.count == 1 {
                forced.append(edge)
                if seen.insert(choices[0]).inserted { unique.append(choices[0]) }
            }
        }
        forcedEdges = forced
        blockedEdges = blocked
        moves = unique

        // On the unmarked boards, two placements can invalidate a star
        // only in combination with one or more existing neighbours.
        var previous = Neighborhoods(tiles.first?.kind.family.isPenrose == false ? tiles : [])
        forcedConflict = unique.contains { tile in
            let conflict = previous.patch(near: tile.center).check(tile) != .legal
            previous.insert(tile)
            return conflict
        }
    }
}

/// Every tile fits inside a unit disk about its vertex mean. A candidate
/// touching an edge endpoint is within one unit of that endpoint by center,
/// and a colliding neighbor within two more. A fourth unit allows for
/// projection roundoff. Patch performs the actual tests on exact vertices.
private struct Neighborhoods {
    private var cells = [SIMD2<Int>: [(Tile, CGPoint)]]()

    init(_ tiles: [Tile]) {
        for tile in tiles { insert(tile) }
    }

    private func cell(_ p: CGPoint) -> SIMD2<Int> {
        SIMD2(Int(floor(p.x / 4)), Int(floor(p.y / 4)))
    }

    mutating func insert(_ tile: Tile) {
        let p = tile.center
        cells[cell(p), default: []].append((tile, p))
    }

    func patch(near p: CGPoint) -> Patch {
        let key = cell(p)
        var nearby = [Tile]()
        for x in -1...1 {
            for y in -1...1 {
                guard let items = cells[key &+ SIMD2(x, y)] else { continue }
                for (tile, q) in items {
                    let dx = p.x - q.x, dy = p.y - q.y
                    if dx * dx + dy * dy <= 16 { nearby.append(tile) }
                }
            }
        }
        return Patch(nearby)
    }
}
