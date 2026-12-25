import CoreGraphics
import PenroseCore

func + (p: CGPoint, q: CGPoint) -> CGPoint { CGPoint(x: p.x + q.x, y: p.y + q.y) }
func - (p: CGPoint, q: CGPoint) -> CGPoint { CGPoint(x: p.x - q.x, y: p.y - q.y) }
func * (p: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: p.x * k, y: p.y * k) }
func length(_ v: CGPoint) -> CGFloat { hypot(v.x, v.y) }

extension Edge {
    func distance(to p: CGPoint) -> CGFloat {
        let a = self.a.point, d = b.point - a, v = p - a
        let u = (d.x * v.x + d.y * v.y) / (d.x * d.x + d.y * d.y)
        return length(v - d * min(1, max(0, u)))
    }
}

extension Tile {
    var poseTitle: String { kind.title + (mirrored ? " (flipped)" : "") }

    var path: CGPath {
        let p = CGMutablePath()
        p.addLines(between: vertices.map(\.point))
        p.closeSubpath()
        return p
    }

    // Quantize each footprint once. A cyclic relabeling changes only
    // the starting corner, preserving all lattice vertices.
    private static func template(_ kind: Kind, turn: Int, mirrored: Bool = false) -> Tile {
        let tile = Tile(kind, turn: turn, mirrored: mirrored)
        guard tile.turn >= kind.matchingOrientationCount else { return tile }
        return tile.translated(by: .zero - tile.matchingPose.origin)
    }

    // Choose a lattice pivot once per prototile orientation. Changing from
    // one local offset to the next telescopes exactly after a full turn.
    var pivot: Vertex {
        if kind.family == .rhombs && turn >= 5 {
            return Tile(kind, turn: turn - 5).pivot + Tile(kind, turn: turn).vertices[2]
        }
        let tile = Tile.template(kind, turn: turn)
        return Vertex.near(tile.center, order: kind.family.order) - tile.origin
    }

    func spun(_ step: Int) -> Tile {
        let n = kind.orientationCount
        let after = Tile(kind, turn: (turn + step + n) % n, mirrored: mirrored)
        return after.translated(by: origin + pivot - after.pivot).carryingMarkings(of: self)
    }

    static func floating(_ kind: Kind, turn: Int, mirrored: Bool = false, center: CGPoint) -> Tile {
        let shape = Tile.template(kind, turn: turn, mirrored: mirrored)
        return shape.translated(by: .near(center - shape.center, order: kind.family.order))
    }
}

/// Spatial lookup for long P3 worms. The pointer can select an edge up to
/// 1.15 units away. An attached rhomb and any touching rhomb each have
/// diameter < 2, so their origins lie within 1.15 + 2 + 2 < 6 units.
/// Only the search is approximate. Patch checks the original lattice tiles.
struct RhombIndex {
    private var cells = [SIMD2<Int>: [Int]]()

    init?(_ tiles: [Tile]) {
        guard tiles.count > 4096, tiles.first?.kind.family == .rhombs else { return nil }
        for (i, tile) in tiles.enumerated() {
            cells[Self.cell(tile.origin.point), default: []].append(i)
        }
    }

    private static func cell(_ point: CGPoint) -> SIMD2<Int> {
        SIMD2(Int(floor(point.x / 6)), Int(floor(point.y / 6)))
    }

    func indices(near point: CGPoint) -> [Int] {
        let key = Self.cell(point)
        var result: [Int] = []
        for x in -1...1 {
            for y in -1...1 {
                if let bucket = cells[key &+ SIMD2(x, y)] { result += bucket }
            }
        }
        // Preserve tie breaking at vertices and selection of the top tile.
        return result.sorted()
    }
}

/// Cache exact fits only while the canvas has one unchanged patch. Reset on
/// edits and on entering or leaving a drag that removes a tile from the patch.
/// Brush order, handedness, decorated turns and pointer scoring stay live.
final class PreviewFitCache {
    private struct Key: Hashable {
        let edge: Edge
        let kind: Kind
        let strict: Bool
    }

    private var fits = [Key: [Tile]]()
    private var order = [Key]()
    private var oldest = 0

    func reset() {
        fits.removeAll(keepingCapacity: true)
        order.removeAll(keepingCapacity: true)
        oldest = 0
    }

    fileprivate func placements(on edge: Edge, kind: Kind, strict: Bool, in patch: Patch) -> [Tile] {
        let key = Key(edge: edge, kind: kind, strict: strict)
        if let found = fits[key] { return found }
        let result = patch.placements(on: edge, kind: kind, strict: strict)
        // Bound memory when tracing long boundaries, including edges with no fit.
        if order.count < 1024 {
            order.append(key)
        } else {
            fits.removeValue(forKey: order[oldest])
            order[oldest] = key
            oldest = (oldest + 1) % order.count
        }
        fits[key] = result
        return result
    }
}

/// Pick a target edge from the pointer or a nearby empty slot. Keep the
/// complete list for this edge so that Tab never commits a speculative move.
struct Preview {
    let edge: Edge?
    let choices: [Tile]
    var index: Int = 0
    var tile: Tile? { choices.isEmpty ? nil : choices[index] }

    init(point p: CGPoint, scale: CGFloat, patch: Patch, kind: Kind, turn: Int, mirrored: Bool = false,
         strict: Bool, dragging: Bool, free: Bool, fitCache: PreviewFitCache? = nil, lifted: Tile? = nil) {
        var floating = Tile.floating(kind, turn: turn, mirrored: mirrored, center: p)
        if let lifted { floating = floating.carryingMarkings(of: lifted) }
        let magnet = min(0.26, max(0.11, 17 / scale))
        if !free {
            let nearby = patch.boundary.compactMap { edge -> (Edge, CGFloat)? in
                let d = edge.distance(to: p)
                return d < 1.15 ? (edge, d) : nil
            }.sorted { $0.1 < $1.1 }

            // A lifted tile can only translate. Match the actual edge vector,
            // including the cut edges of C4/F4. Strict checks the resulting
            // contact at its exact position, just like a rigid paste.
            let sides = dragging ? floating.edges : []
            let kinds = [kind] + kind.family.kinds.filter { $0 != kind }
            func candidates(_ e: Edge) -> [Tile] {
                if dragging {
                    return sides.compactMap { side in
                        guard side.b - side.a == e.a - e.b else { return nil }
                        return floating.translated(by: e.b - side.a)
                    }
                }
                let fits = kinds.flatMap { candidate in
                    fitCache?.placements(on: e, kind: candidate, strict: strict, in: patch)
                        ?? patch.placements(on: e, kind: candidate, strict: strict)
                }
                guard kind.family == .socolar || kind.family == .octagonal else { return fits }
                // Star checks count footprints. Tab also offers every decorated
                // starting corner of each fit, without changing any neighbor.
                return fits.flatMap { tile -> [Tile] in
                    let period = tile.kind.matchingOrientationCount
                    return tile.edges.compactMap { side in
                        guard side.direction % period == tile.turn else { return nil }
                        return Tile(tile.kind, at: side.a, turn: side.direction)
                    }
                }
            }
            func preferred(_ options: [Tile]) -> Int {
                guard !dragging, kind.family.isBoyle || kind.family == .socolar ||
                    kind.family == .octagonal else { return 0 }
                let sameFace: (Tile) -> Bool = { $0.kind == kind && $0.mirrored == mirrored }
                return options.firstIndex(where: { sameFace($0) && $0.turn == floating.turn })
                    ?? options.firstIndex(where: sameFace)
                    ?? options.firstIndex(where: { $0.kind == kind && $0.turn == floating.turn }) ?? 0
            }
            // Pointing directly at an open edge also reports blocked edges.
            if let (nearest, distance) = nearby.first, distance < magnet, !dragging {
                edge = nearest
                choices = candidates(nearest)
                index = preferred(choices)
                return
            }

            var best = CGFloat.infinity
            var target: (Edge, [Tile], Int)?
            for (e, _) in nearby {
                let options = candidates(e)
                for (i, candidate) in options.enumerated() {
                    let distance = length(candidate.center - p)
                    guard distance < magnet || (!dragging && candidate.path.contains(p)) else { continue }
                    let cost = distance + (candidate.kind == kind ? 0 : 0.38)
                        + (candidate.turn == floating.turn ? 0 : 0.03)
                        + (candidate.kind == kind && candidate.mirrored != mirrored ? 0.05 : 0)
                    if cost < best {
                        best = cost
                        target = (e, options, i)
                    }
                }
            }
            if let (e, options, i) = target {
                edge = e
                choices = options
                index = i
                return
            }
            if dragging, let (nearest, distance) = nearby.first, distance < magnet {
                let options = candidates(nearest)
                if !options.isEmpty {
                    edge = nearest
                    choices = options
                    index = preferred(options)
                    return
                }
            }
        }
        edge = nil
        choices = [floating]
    }

    mutating func cycle(_ step: Int) {
        guard !choices.isEmpty else { return }
        index = (index + step + choices.count) % choices.count
    }
}
