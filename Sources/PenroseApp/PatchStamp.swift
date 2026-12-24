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

/// A paste can translate and rotate, but snapping never changes a tile's
/// hand or turn. Only the common translation of a free drop is quantized.
struct PatchStamp {
    static let type = NSPasteboard.PasteboardType("org.penrose.tabletop.tiles")
    private let family: Family
    private var installed = TileNeighborhood()
    private var sockets = [SIMD2<Int>: [Edge]]()
    private var shape: [Tile]
    private var boundary: [Edge]
    private var center: CGPoint

    struct Placement {
        let tiles: [Tile]
        let verdict: Verdict
        let snapped: Bool
    }

    init?(_ tiles: [Tile], family: Family, board: [Tile], patch: Patch) {
        guard let first = tiles.first, tiles.allSatisfy({ $0.kind.family == family }) else { return nil }
        self.family = family
        let anchor = first.origin
        shape = tiles.map { $0.translated(by: .zero - anchor) }
        center = Self.center(of: shape)
        boundary = Patch(shape).boundary
        for tile in board { installed.insert(tile) }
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
        shape = shape.map { tile in
            Tile(tile.kind, at: tile.origin.rotated(by: step), turn: tile.turn + step, mirrored: tile.mirrored)
        }
        center = Self.center(of: shape)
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
        let tiles: [Tile]
        if snapped == nil, shape.count == 1 {
            // Share the brush's exact quarter-turn pivot for marked squares.
            let tile = shape[0]
            tiles = [.floating(tile.kind, turn: tile.turn, mirrored: tile.mirrored, center: point)]
        } else {
            let delta = snapped ?? Vertex.near(shift, order: family.order)
            tiles = shape.map { $0.translated(by: delta) }
        }
        return Placement(tiles: tiles, verdict: installed.check(tiles, family: family), snapped: snapped != nil)
    }
}
