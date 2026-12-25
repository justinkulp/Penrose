import Foundation
import CoreGraphics

/// Internal coordinates at the tile's own starting vertex. Keep the
/// original turn so repeated rotations never accumulate numerical error.
struct A1Registration: Hashable, Codable, Sendable {
    let x, y: CGFloat
    let m, n, turn, tieTurn: Int

    func valid(for family: Family) -> Bool {
        (family == .octagonal || family == .socolar) &&
        abs(x) <= 4 && abs(y) <= 4 && (1...2).contains(m) && (1...2).contains(n) &&
        (0..<family.order).contains(turn) && (0..<family.order).contains(tieTurn)
    }
}

/// Refined A1 decorations of Boyle & Steinhardt (Figs. 11, 28).
/// A projection fit is for analysis and generating new patches. For display
/// use init(placed:), which never re-solves a board after a placement.
public struct AmmannGrid: Sendable {
    public struct Segment: Equatable, Sendable {
        /// Index of the normal, modulo half the rotational order.
        public let normal: Int
        public let a, b: CGPoint
    }
    /// Fitted arrows are absent when there is no common window. Isolated
    /// bars still show what each tile carries, including in previews.
    public struct Decoration: Equatable, Sendable {
        public fileprivate(set) var segments = [Segment]()
        public fileprivate(set) var arrows = [OriginalArrow]()
        public var isEmpty: Bool { segments.isEmpty && arrows.isEmpty }
    }

    public let decorations: [Decoration]
    public var segments: [[Segment]] { decorations.map(\.segments) }
    /// Number of tiles for which a shared projection could not be fitted.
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
        for group in Self.components(corners) {
            let first = group[0]
            guard let fit = OtherTilings.gridPhase(group.map { tiles[$0] }) else {
                unresolved += group.count
                // Leave the arrows empty. Conversion must never treat isolated
                // decorations as evidence for a shared projection.
                if group.count > 1 {
                    for index in group {
                        pieces[index].segments = Self.localDecoration(tiles[index]).segments
                    }
                }
                continue
            }
            let families = Self.lineFamilies(family, phase: CGPoint(x: fit.x, y: fit.y), m: fit.m, n: fit.n)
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

    private static func lineFamilies(_ family: Family, phase: CGPoint, m: Int, n: Int) -> [LineFamily] {
        let axes = family == .octagonal ? [0,1,2,3] : [0,1,4,5,8,9]
        return axes.map { j in
            let star = Vertex.unit(j * (family.order / 2 - 1), order: family.order).point
            return LineFamily(axis: j % (family.order/2),
                              normal: Vertex.unit(j, order: family.order).point,
                              phase: star.x * phase.x + star.y * phase.y,
                              residue: family == .octagonal ? 0 : (j.isMultiple(of: 2) ? m : n))
        }
    }

    private static func components(_ corners: [[Vertex]]) -> [[Int]] {
        var incident = [Vertex: [Int]]()
        for (i, ring) in corners.enumerated() {
            for v in ring { incident[v, default: []].append(i) }
        }
        var result = [[Int]]()
        var visited = Set<Int>()
        for first in corners.indices where visited.insert(first).inserted {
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
            result.append(group)
        }
        return result
    }

    /// Register a generated patch once, before it becomes editable. A
    /// translation of the origin adds its star image to the internal phase.
    public static func preservingFit(_ tiles: [Tile], legacy: Bool = false) -> [Tile] {
        guard let family = tiles.first?.kind.family, family == .octagonal || family == .socolar,
              tiles.allSatisfy({ $0.kind.family == family }) else { return tiles }
        var result = tiles
        for group in components(tiles.map(\.vertices)) where group.count > 1 || legacy {
            guard let fit = OtherTilings.gridPhase(group.map { tiles[$0] }, legacySingle: legacy) else { continue }
            for index in group where tiles[index].a1 == nil {
                let delta = tiles[index].origin - fit.origin
                let p = ArrowFit.internalPoint(delta), q = delta.coefficients
                let m = family == .octagonal ? 1 : modulo(fit.m + q[0] - q[2], 3)
                let n = family == .octagonal ? 1 : modulo(fit.n + q[1] - q[3], 3)
                result[index].a1 = A1Registration(x: fit.x + p.x, y: fit.y + p.y,
                                                  m: m, n: n, turn: tiles[index].turn,
                                                  tieTurn: group.count == 1 ? tiles[index].turn : 0)
            }
        }
        return result
    }

    public init(placed tiles: [Tile]) {
        decorations = tiles.map(Self.localDecoration)
        unresolvedCount = 0
    }

    // At most one template per pose. A single-tile fit never uses the
    // fallback above, even if a future shape has no isolated solution.
    private static let templates: [Kind: [Decoration]] = {
        var result = [Kind: [Decoration]]()
        for kind in Kind.allCases where kind.family == .octagonal || kind.family == .socolar {
            result[kind] = (0..<kind.orientationCount).map { turn in
                AmmannGrid([Tile(kind, turn: turn)]).decorations[0]
            }
        }
        return result
    }()

    private static func localDecoration(_ tile: Tile) -> Decoration {
        guard let registration = tile.a1 else { return freeDecoration(tile) }
        let family = tile.kind.family, order = family.order
        let steps = modulo(tile.turn - registration.turn, order)
        let r = Vertex.unit((order / 2 - 1) * steps, order: order).point
        let phase = CGPoint(x: r.x * registration.x - r.y * registration.y,
                            y: r.y * registration.x + r.x * registration.y)
        var (m, n) = (registration.m, registration.n)
        if order == 12 {
            for _ in 0..<steps { (m, n) = (3 - n, m) }
        }
        let ring = Tile(tile.kind, turn: tile.turn).vertices
        let points = ring.map(\.point)
        var piece = Decoration()
        piece.arrows = ArrowFit(phase: phase, m: m, n: n, turn: (steps + registration.tieTurn) % order, order: order).marks(ring)
        for line in lineFamilies(family, phase: phase, m: m, n: n) {
            line.appendClipped(points, origin: tile.origin.point, to: &piece.segments)
        }
        return piece
    }

    private static func freeDecoration(_ tile: Tile) -> Decoration {
        guard let poses = templates[tile.kind] else { return Decoration() }
        var piece = poses[tile.turn]
        let offset = tile.origin.point
        piece.segments = piece.segments.map {
            Segment(normal: $0.normal,
                    a: CGPoint(x: $0.a.x + offset.x, y: $0.a.y + offset.y),
                    b: CGPoint(x: $0.b.x + offset.x, y: $0.b.y + offset.y))
        }
        return piece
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
