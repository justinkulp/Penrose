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
    var path: CGPath {
        let p = CGMutablePath()
        p.addLines(between: vertices.map(\.point))
        p.closeSubpath()
        return p
    }

    // Choose a lattice pivot once per prototile orientation. Changing from
    // one local offset to the next telescopes exactly after a full turn.
    var pivot: Vertex {
        if kind.family == .rhombs && turn >= 5 {
            return Tile(kind, turn: turn - 5).pivot + Tile(kind, turn: turn).vertices[2]
        }
        return Vertex.near(Tile(kind, turn: turn).center, order: kind.family.order)
    }

    func spun(_ step: Int) -> Tile {
        let n = kind.orientationCount
        let after = Tile(kind, turn: (turn + step + n) % n)
        return after.translated(by: origin + pivot - after.pivot)
    }

    static func floating(_ kind: Kind, turn: Int, center: CGPoint) -> Tile {
        let shape = Tile(kind, turn: turn)
        return shape.translated(by: .near(center - shape.center, order: kind.family.order))
    }
}

/// Pick a target edge from the pointer or a nearby empty slot. Keep the
/// complete list for this edge so that Tab never commits a speculative move.
struct Preview {
    let edge: Edge?
    let choices: [Tile]
    var index: Int = 0
    var tile: Tile? { choices.isEmpty ? nil : choices[index] }

    init(point p: CGPoint, scale: CGFloat, patch: Patch, kind: Kind, turn: Int,
         strict: Bool, dragging: Bool, free: Bool) {
        let floating = Tile.floating(kind, turn: turn, center: p)
        let magnet = min(0.26, max(0.11, 17 / scale))
        if !free {
            let nearby = patch.boundary.compactMap { edge -> (Edge, CGFloat)? in
                let d = edge.distance(to: p)
                return d < 1.15 ? (edge, d) : nil
            }.sorted { $0.1 < $1.1 }

            let kinds = dragging ? [kind] : [kind] + kind.family.kinds.filter { $0 != kind }
            func candidates(_ e: Edge) -> [Tile] {
                kinds.flatMap { patch.placements(on: e, kind: $0, strict: strict) }
            }
            // Pointing directly at an open edge also reports blocked edges.
            if let (nearest, distance) = nearby.first, distance < magnet, !dragging {
                edge = nearest
                choices = candidates(nearest)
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
                        + (candidate.turn == turn ? 0 : 0.03)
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
