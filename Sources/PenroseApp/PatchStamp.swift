import AppKit
import PenroseCore

/// Candidates in a batch must be checked against one another as well as
/// the existing board. The buckets only narrow the search. Patch decides
/// every incidence, including contacts at a vertex shared by several tiles.
struct TileNeighborhood {
    private var cells = [SIMD2<Int>: [Tile]]()

    private func cell(_ point: CGPoint) -> SIMD2<Int> {
        SIMD2(Int(floor(point.x / 3)), Int(floor(point.y / 3)))
    }

    mutating func insert(_ tile: Tile) {
        cells[cell(tile.center), default: []].append(tile)
    }

    private func nearby(_ point: CGPoint) -> [Tile] {
        let key = cell(point)
        var result = [Tile]()
        for x in -1...1 {
            for y in -1...1 { result += cells[key &+ SIMD2(x, y)] ?? [] }
        }
        return result
    }

    func check(_ tiles: [Tile], family: Family) -> Verdict {
        var added = TileNeighborhood()
        var verdict = Verdict.legal
        for tile in tiles {
            guard tile.kind.family == family,
                  tile.origin.coefficients.allSatisfy({ $0.magnitude <= 1 << 48 }) else { return .blocked }
            let center = tile.center
            let local = Patch(nearby(center) + added.nearby(center))
            switch local.check(tile) {
            case .blocked: return .blocked
            case .mismatch: verdict = .mismatch
            case .legal: break
            }
            added.insert(tile)
        }
        return verdict
    }
}

extension Tile {
    func rotatedAround(_ pivot: Vertex, by step: Int) -> Tile {
        Tile(kind, at: pivot + (origin - pivot).rotated(by: step), turn: turn + step, mirrored: mirrored)
            .carryingMarkings(of: self)
    }
}

/// A paste can translate and rotate, but snapping never changes a tile's
/// hand or turn. Only the common translation of a free drop is quantized.
struct PatchStamp {
    static let type = NSPasteboard.PasteboardType("org.penrose.tabletop.tiles")
    private let family: Family
    private var installed = TileNeighborhood()
    private var boardBounds = CGRect.null
    // One pose, one stationary board. Only the socket or translation can vary.
    private final class Memo {
        var snapped: (delta: Vertex, drop: Placement)?
        var detached: Verdict?
    }
    private var memo = Memo()
    private var sockets = [SIMD2<Int>: [Edge]]()
    private(set) var shape: [Tile]
    private let grip: Int?
    private let initial: Vertex
    private var boundary: [Edge]
    private var center: CGPoint

    struct Placement {
        let tiles: [Tile]
        let verdict: Verdict
        let snapped: Bool
    }

    init?(_ tiles: [Tile], family: Family, board: [Tile], patch: Patch, grip: Int? = nil) {
        guard let first = tiles.first, tiles.allSatisfy({ $0.kind.family == family }) else { return nil }
        self.family = family
        self.grip = grip
        let anchor = grip.map { tiles[$0].origin } ?? first.origin
        initial = grip == nil ? .zero(order: family.order) : anchor
        shape = tiles.map { $0.translated(by: .zero - anchor) }
        if let grip { center = shape[grip].center }
        else { center = Self.center(of: shape) }
        let lifted = Patch(shape)
        boundary = lifted.boundary
        // A grab is a subset of an already validated board. Its shapes cannot
        // overlap, so the patch we built for snapping also certifies a clean
        // internal fit. Clipboard payloads always get the full placement check.
        if grip != nil, lifted.mismatchedEdges.isEmpty, lifted.mismatchedVertices.isEmpty {
            memo.detached = .legal
        }
        for tile in board {
            installed.insert(tile)
            boardBounds = boardBounds.union(CGRect(origin: tile.origin.point, size: .zero))
        }
        // Every tile lies within 2.1 edge lengths of its origin.
        if !boardBounds.isNull { boardBounds = boardBounds.insetBy(dx: -5, dy: -5) }
        for edge in patch.boundary {
            sockets[Self.cell(edge.b.point), default: []].append(edge)
        }
    }

    private static func center(of tiles: [Tile]) -> CGPoint {
        tiles.reduce(CGPoint.zero) { $0 + $1.center } * (1 / CGFloat(tiles.count))
    }

    private static func cell(_ p: CGPoint) -> SIMD2<Int> {
        SIMD2(Int(floor(p.x / 2)), Int(floor(p.y / 2)))
    }

    mutating func rotate(_ step: Int) {
        let prior = memo.detached
        memo = Memo()
        memo.detached = prior
        let zero = Vertex.zero(order: family.order)
        shape = shape.map { $0.rotatedAround(zero, by: step) }
        if let grip { center = shape[grip].center }
        else { center = Self.center(of: shape) }
        boundary = Patch(shape).boundary
    }

    private func snap(_ shift: CGPoint, magnet: CGFloat) -> Vertex? {
        guard !sockets.isEmpty else { return nil }
        var best: Vertex?
        var distance = magnet
        for side in boundary {
            let key = Self.cell(side.a.point + shift)
            for x in -1...1 {
                for y in -1...1 {
                    guard let edges = sockets[key &+ SIMD2(x, y)] else { continue }
                    for edge in edges where edge.a - edge.b == side.b - side.a {
                        let delta = edge.b - side.a
                        var d = length(delta.point - shift)
                        // As with the ordinary brush, a single tile can also
                        // be offered directly to the midpoint of an open edge.
                        if shape.count == 1 { d = min(d, edge.distance(to: center + shift)) }
                        if d < distance { distance = d; best = delta }
                    }
                }
            }
        }
        return best
    }

    func placement(at point: CGPoint, scale: CGFloat, free: Bool) -> Placement {
        let shift = point - center
        let snapped = free ? nil : snap(shift, magnet: min(0.26, max(0.11, 17 / scale)))
        if let snapped, let saved = memo.snapped, saved.delta == snapped { return saved.drop }
        let tiles: [Tile]
        if snapped == nil, shape.count == 1 {
            // Quantize the footprint without discarding the copied registration.
            let tile = shape[0]
            tiles = [.floating(tile.kind, turn: tile.turn, mirrored: tile.mirrored, center: point).carryingMarkings(of: tile)]
        } else {
            // Quantize the displacement from the grab, never an existing lattice position.
            let delta = snapped ?? (initial + Vertex.near(shift - initial.point, order: family.order))
            tiles = shape.map { $0.translated(by: delta) }
        }
        let verdict: Verdict
        if snapped == nil, tiles.count > 1,
           boardBounds.isNull || !tiles.contains(where: { boardBounds.contains($0.origin.point) }) {
            // Disjoint rigid translations preserve every internal incidence.
            // Always recheck coordinate limits, which depend on translation.
            if !tiles.allSatisfy({ $0.origin.coefficients.allSatisfy { $0.magnitude <= 1 << 48 } }) {
                verdict = .blocked
            } else if let saved = memo.detached {
                verdict = saved
            } else {
                verdict = installed.check(tiles, family: family)
                memo.detached = verdict
            }
        } else {
            verdict = installed.check(tiles, family: family)
        }
        let drop = Placement(tiles: tiles, verdict: verdict, snapped: snapped != nil)
        if let snapped { memo.snapped = (snapped, drop) }
        return drop
    }
}
