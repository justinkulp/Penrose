#if DEBUG
import Foundation

extension OtherTilings {
    /// Diagnostic for the regression suite only. Never called by Inflate.
    public static func checkInflationProjection(_ input: [Tile], children: [Tile]) throws -> String? {
        guard !input.isEmpty else { return "Empty patch." }
        return try InflationFit.crossCheck(ordered(input), children: children)
    }

    /// One cut for the whole marked board. The shape of a finite patch alone
    /// need not determine the same window, keys or boundary completions.
    private struct InflationFit {
        let parent: Cut
        let tieTurn: Int
        // Even roundoff-sized differences can straddle a child key boundary.
        var storedExtrema: [Point] = []

        private static func star(_ delta: Vertex) -> Point {
            let p = ArrowFit.internalPoint(delta)
            return Point(p.x, p.y)
        }

        // Attach the chosen phase at the tile's own starting corner, using
        // exact lattice differences before the internal-space projection.
        private static func placed(_ tile: Tile, on cut: Cut, tie: Int) -> Tile? {
            let delta = tile.origin - cut.origin
            let q = delta.coefficients, p = cut.phase + star(delta)
            let m = cut.order == 8 ? 1 : modulo(cut.m + q[0] - q[2], 3)
            let n = cut.order == 8 ? 1 : modulo(cut.n + q[1] - q[3], 3)
            let registration = A1Registration(x: p.x, y: p.y, m: m, n: n,
                                              turn: tile.turn, tieTurn: tie)
            guard registration.valid(for: tile.kind.family) else { return nil }
            var registered = tile
            registered.a1 = registration
            return registered
        }

        /// A local star is built from neighboring rays. Test the center
        /// and the opposite vertices against their windows as well.
        private static func accepted(_ tile: Tile, by cut: inout Cut) -> Bool {
            let normals = cut.normals, p = cut.phase
            for v in tile.vertices {
                guard cut.constraints(v, test: { j, limit in
                    let u = normals[j]
                    return u.x*p.x + u.y*p.y < limit
                }) else { return false }
            }
            return (try? cut.star(tile.origin).contains(tile.matchingPose)) == true
        }

        // Return nil on a disagreement, otherwise bound the stored phases
        // in the common frame. Exactly replayed registrations need no box.
        private static func verifiedPhases(_ tiles: [Tile], on parent: Cut, tie: Int,
                                           stored: Bool) throws -> [Point]? {
            var cut = parent
            var lo = parent.phase, hi = parent.phase
            for tile in tiles {
                try Task.checkCancellation()
                guard let registered = placed(tile, on: cut, tie: tie),
                      accepted(tile, by: &cut) else { return nil }
                if stored {
                    guard tile.a1 != nil, let r = AmmannGrid.registration(of: tile), let s = registered.a1,
                          r.m == s.m, r.n == s.n, r.tieTurn == s.tieTurn,
                          // A larger discrepancy goes straight to a fresh
                          // fit. Proximity alone never certifies the arrows.
                          hypot(r.x-s.x, r.y-s.y) < 1e-13 else { return nil }
                    if r.x != s.x || r.y != s.y {
                        let p = Point(r.x, r.y) - star(tile.origin - parent.origin)
                        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
                        hi = Point(max(hi.x, p.x), max(hi.y, p.y))
                    }
                }
                // Compare the marks themselves, even for a singular phase.
                let offset = Vertex.zero(order: cut.order) - tile.origin
                let pair = [tile, registered].map { $0.translated(by: offset) }
                let marks = AmmannGrid(placed: pair).decorations
                guard marks[0] == marks[1] else { return nil }
            }
            guard lo != hi else { return [] }
            let xs = lo.x == hi.x ? [lo.x] : [lo.x, hi.x]
            let ys = lo.y == hi.y ? [lo.y] : [lo.y, hi.y]
            return xs.flatMap { x in ys.map { Point(x, $0) } }
        }

        /// Convex phase cell in the face's own coordinates. The signs on
        /// every edge pick exactly one cell of the vertex-key subdivision.
        private static func cell(_ tile: Tile) -> (polygon: [Point], m: Int, n: Int)? {
            guard let r = AmmannGrid.registration(of: tile) else { return nil }
            let arrows = AmmannGrid(placed: [tile]).decorations[0].arrows
            guard arrows.count == tile.vertices.count else { return nil }
            let evidence = ConversionArrows(keys: arrows.map(\.vertexDirection),
                                            signs: arrows.map(\.edgeSign),
                                            socolarKeys: tile.kind.family == .socolar ? arrows.compactMap(\.socolarKey) : nil)
            guard let (cells, m, n) = evidence.regions(for: tile), cells.count == 1,
                  m == r.m, n == r.n else { return nil }
            var polygon = cells[0]
            AmmannGrid.lineBounds(of: tile, registration: r) { axis, lo, hi in
                polygon = ConversionArrows.clip(polygon, axis, hi)
                polygon = ConversionArrows.clip(polygon, -axis, -lo)
            }
            return polygon.count >= 3 ? (polygon, m, n) : nil
        }

        /// The half-planes enclosing a counterclockwise cell, translated
        /// to coordinates at the common anchor.
        private static func bounds(_ polygon: [Point], offset: Point,
                                   visit: (Point, Double) -> Bool) -> Bool {
            var a = polygon.last!
            for b in polygon {
                let e = b - a
                let length = hypot(e.x, e.y)
                if length > 1e-13 {
                    let normal = Point(e.y, -e.x) / length
                    let d = a - offset
                    if !visit(normal, normal.x*d.x + normal.y*d.y) { return false }
                }
                a = b
            }
            return true
        }

        private static func compatible(_ tiles: [Tile]) throws -> InflationFit? {
            let first = tiles[0], anchor = first.origin, order = anchor.order
            guard let r = AmmannGrid.registration(of: first) else { return nil }
            let initial = Cut(origin: anchor, phase: Point(r.x, r.y), m: r.m, n: r.n)
            if first.a1 != nil,
               let extrema = try verifiedPhases(tiles, on: initial, tie: r.tieTurn, stored: true) {
                return InflationFit(parent: initial, tieTurn: r.tieTurn, storedExtrema: extrema)
            }
            var region = [Point(-4,-4), Point(4,-4), Point(4,4), Point(-4,4)]
            for tile in tiles {
                try Task.checkCancellation()
                let delta = tile.origin - anchor, q = delta.coefficients
                guard let (local, m, n) = cell(tile),
                      order == 8 || (modulo(r.m + q[0] - q[2], 3) == m &&
                                     modulo(r.n + q[1] - q[3], 3) == n) else { return nil }
                guard bounds(local, offset: star(delta), visit: { axis, limit in
                    region = ConversionArrows.clip(region, axis, limit)
                    return region.count >= 3
                }) else { return nil }
            }
            // The area centroid is independent of corner order and repeated
            // constraints. Reject zero-width cells from conflicting arrows.
            let base = region[0]
            var area = 0.0, center = Point.zero
            for i in 1..<(region.count-1) {
                let a = region[i] - base, b = region[i+1] - base
                let weight = a.x*b.y - a.y*b.x
                area += weight
                center += (a+b)*weight
            }
            guard area > 1e-14 else { return nil }
            let phase = base + center/(3*area)
            let cut = Cut(origin: anchor, phase: phase, m: r.m, n: r.n)
            guard try verifiedPhases(tiles, on: cut, tie: r.tieTurn, stored: false) != nil else { return nil }
            return InflationFit(parent: cut, tieTurn: r.tieTurn)
        }

        // Edge signs and key sectors have convex decision cells. Test the
        // box corners with the same tie displacement as the placed artwork.
        private static func arrowsAgree(_ face: Tile, on child: Cut, extrema: [Point]) -> Bool {
            guard let r = face.a1 else { return false }
            let offset = star(face.origin - child.origin)
            let ring = Tile(face.kind, turn: face.turn).vertices
            func marks(_ p: Point) -> [OriginalArrow] {
                ArrowFit(phase: CGPoint(x: p.x, y: p.y), m: r.m, n: r.n,
                         turn: r.tieTurn, order: child.order).marks(ring)
            }
            let expected = marks(Point(r.x, r.y))
            return extrema.allSatisfy { marks($0 + offset) == expected }
        }

        /// The cut is only a witness. It cannot add, drop or remark a face.
        static func crossCheck(_ tiles: [Tile], children: [Tile]) throws -> String? {
            guard let fit = try compatible(tiles) else {
                return "The tiles inflate locally, but one projection could not verify the whole board. Check the preview before applying."
            }
            var child = fit.parent.inflated
            // Reverse the infinitesimal with the octagonal conjugate.
            let factor = child.order == 8 ? 1 - sqrt(2.0) : 2 - sqrt(3.0)
            let tie = modulo(fit.tieTurn + (factor < 0 ? child.order/2 : 0), child.order)
            let extrema = fit.storedExtrema.map { $0 * factor }.filter { $0 != child.phase }
            for tile in children {
                try Task.checkCancellation()
                guard accepted(tile, by: &child),
                      let face = placed(tile, on: child, tie: tie) else {
                    return "The projection disagrees with a child position. The preview keeps the local substitution."
                }
                let offset = Vertex.zero(order: child.order) - tile.origin
                let pair = [tile, face].map { $0.translated(by: offset) }
                let marks = AmmannGrid(placed: pair).decorations
                guard marks[0] == marks[1],
                      extrema.isEmpty || arrowsAgree(face, on: child, extrema: extrema) else {
                    return "The projection could not verify every child marking. The preview keeps the local arrows, keys and A1 lines."
                }
            }
            return nil
        }
    }
}
#endif
