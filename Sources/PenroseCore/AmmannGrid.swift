import Foundation
import CoreGraphics

/// Refined A1 decorations of Boyle & Steinhardt (Figs. 11, 28).
/// Fit one internal translation per connected patch. A finite patch can
/// allow several translations, so the overlay may change when a tile is added.
public struct AmmannGrid: Sendable {
    public struct Segment: Equatable, Sendable {
        /// Index of the normal, modulo half the rotational order.
        public let normal: Int
        public let a, b: CGPoint
    }
    /// Both drawings use the same fitted component, including in previews.
    public struct Decoration: Equatable, Sendable {
        public fileprivate(set) var segments = [Segment]()
        public fileprivate(set) var arrows = [OriginalArrow]()
        public var isEmpty: Bool { segments.isEmpty && arrows.isEmpty }
    }

    public let decorations: [Decoration]
    public var segments: [[Segment]] { decorations.map(\.segments) }
    public let unresolvedCount: Int

    public init(_ tiles: [Tile]) {
        var pieces = [Decoration](repeating: Decoration(), count: tiles.count)
        var unresolved = 0
        guard let family = tiles.first?.kind.family,
              family == .octagonal || family == .socolar,
              tiles.allSatisfy({ $0.kind.family == family }) else {
            decorations = pieces
            unresolvedCount = 0
            return
        }
        let corners = tiles.map(\.vertices)
        var incident = [Vertex: [Int]]()
        for (i, ring) in corners.enumerated() {
            for v in ring { incident[v, default: []].append(i) }
        }

        var visited = Set<Int>()
        for first in tiles.indices where visited.insert(first).inserted {
            var group = [first]
            var cursor = 0
            while cursor < group.count {
                for v in corners[group[cursor]] {
                    for neighbor in incident.removeValue(forKey: v) ?? [] where visited.insert(neighbor).inserted {
                        group.append(neighbor)
                    }
                }
                cursor += 1
            }
            guard let fit = OtherTilings.gridPhase(group.map { tiles[$0] }) else {
                unresolved += group.count
                continue
            }
            let axes = family == .octagonal ? [0,1,2,3] : [0,1,4,5,8,9]
            let families = axes.map { j -> LineFamily in
                let star = Vertex.unit(j * (family == .octagonal ? 3 : 5), order: family.order).point
                return LineFamily(axis: j % (family.order/2),
                                  normal: Vertex.unit(j, order: family.order).point,
                                  phase: star.x * fit.x + star.y * fit.y,
                                  residue: family == .octagonal ? 0 : (j.isMultiple(of: 2) ? fit.m : fit.n))
            }
            let offset = fit.origin.point
            let arrowFit = ArrowFit(phase: CGPoint(x: fit.x, y: fit.y), m: fit.m, n: fit.n,
                                    turn: group.count == 1 ? tiles[first].turn : 0,
                                    order: family.order)
            for index in group {
                // Take exact differences before projection, even for pieces
                // dragged very far from the canvas origin.
                let local = corners[index].map { $0 - fit.origin }
                let points = local.map(\.point)
                pieces[index].arrows = arrowFit.marks(local)
                for lineFamily in families {
                    lineFamily.appendClipped(points, origin: offset, to: &pieces[index].segments)
                }
            }
        }
        decorations = pieces
        unresolvedCount = unresolved
    }

    /// One quasiperiodically spaced family of parallel lines.
    private struct LineFamily {
        let axis: Int
        let normal: CGPoint
        let phase: CGFloat
        let residue: Int

        private static let q = sqrt(CGFloat(0.5))
        private static let h = sqrt(CGFloat(3))
        private static let lambda = 2 + h

        // Refined 1D cut at unit tile edge, with the internal phase of
        // OtherTilings.Cut. In the octagonal case k = a + b, and the strip
        // |a − q(b + 1/2) + phase| < (1+q)/2 chooses the integer a.
        private func position(_ k: Int) -> CGFloat {
            if residue == 0 {
                let q = Self.q
                let a = ((q * (CGFloat(k) + 0.5) - phase) / (1 + q)).rounded()
                return a + q * (CGFloat(k) - a + 0.5)
            }
            // The two Socolar triples have separate mod-3 residues.
            let u = CGFloat(3*k + 2*residue)
            let b = floor((u + 2*phase/Self.lambda) / Self.h)
            return (u + Self.h * (b + 0.5)) / (2 * Self.lambda)
        }

        func appendClipped(_ points: [CGPoint], origin: CGPoint, to bars: inout [Segment]) {
            let heights = points.map { normal.x * $0.x + normal.y * $0.y }
            guard let lo = heights.min(), let hi = heights.max() else { return }
            // Invert the mean spacing. The rounding in position displaces
            // each line by less than two indices from this linear estimate.
            func estimate(_ x: CGFloat) -> Int {
                if residue == 0 { return Int(floor(x * (1 + Self.q) / (2 * Self.q))) }
                return Int(floor((Self.lambda*x - CGFloat(2*residue)) / 3))
            }
            for k in (estimate(lo)-2)...(estimate(hi)+2) {
                let d = position(k)
                guard d > lo && d < hi else { continue }
                // All five A1 polygons are convex. The bars cross the
                // interiors of two sides, never a vertex or an entire side.
                var start: CGPoint?
                var previous = points.count - 1
                for i in points.indices {
                    defer { previous = i }
                    let a = heights[previous], b = heights[i]
                    guard (a < d) != (b < d) else { continue }
                    let t = (d - a) / (b - a)
                    let p = points[previous], q = points[i]
                    let point = CGPoint(x: origin.x + (p.x + t*(q.x-p.x)),
                                        y: origin.y + (p.y + t*(q.y-p.y)))
                    if let start {
                        bars.append(Segment(normal: axis, a: start, b: point))
                        break
                    }
                    start = point
                }
            }
        }
    }
}
