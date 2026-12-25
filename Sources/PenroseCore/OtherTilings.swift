import Foundation

/// Local marked substitutions for Ammann–Beenker and Socolar.
/// Stampfli's square–triangle rule uses a wheel per vertex.
public enum OtherTilings {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    public static func example(_ family: Family) -> [Tile] {
        switch family {
        case .boyleC4, .boyleF4: return BoyleSamples.tiles(family)
        case .octagonal, .socolar:
            var cut = Cut(origin: .zero(order: family.order), phase: .zero, m: 1, n: 1)
            let radius: CGFloat = family == .octagonal ? 4.55 : 5.4
            return (try? cut.flood(from: cut.origin) { tile in
                let p = tile.center
                return hypot(p.x, p.y) < radius
            }) ?? []
        case .squareTriangle:
            let star = stride(from: 0, to: 12, by: 2).map { Tile(.triangle, turn: $0) }
            return stampfli(star).filter {
                let p = $0.center
                return hypot(p.x, p.y) < 4.6
            }
        default: return []
        }
    }

    public static func inflate(_ tiles: [Tile]) throws -> [Tile] {
        let preview = try inflationPreview(tiles)
        if let warning = preview.warning { throw Failure(warning) }
        return preview.tiles
    }

    /// Use only the marked local rules. Leave the exterior incomplete.
    public static func inflationPreview(_ tiles: [Tile]) throws -> (tiles: [Tile], warning: String?) {
        guard let family = tiles.first?.kind.family, !family.isPenrose,
              tiles.allSatisfy({ $0.kind.family == family }) else {
            throw Failure("Choose one 8-fold or 12-fold patch.")
        }
        guard !family.isBoyle else { throw Failure("Inflation is unavailable for the doubled tile sets.") }
        guard tiles.allSatisfy({ $0.origin.coefficients.allSatisfy { $0.magnitude <= 1 << 48 } }) else {
            throw Failure("The coordinates exceed the supported range.")
        }
        let result: [Tile]
        if family == .squareTriangle {
            result = try completeWheels(tiles)
        } else {
            let ordered = ordered(tiles)
            try checkMarks(ordered)
            result = try family == .octagonal
                ? OctagonalSubstitution.inflate(ordered)
                : SocolarSubstitution.inflate(ordered)
            try checkMarks(result)
        }
        guard result.allSatisfy({ $0.origin.coefficients.allSatisfy { $0.magnitude <= 1 << 48 } }) else {
            throw Failure("The transformed coordinates exceed the supported range.")
        }
        return (result, nil)
    }

    // Reject disagreements even at a point. No parent gets priority.
    private static func checkMarks(_ tiles: [Tile]) throws {
        var vertices = [Vertex: OriginalArrow]()
        var signs = [Edge: Int]()
        for tile in tiles {
            try Task.checkCancellation()
            let arrows = AmmannGrid(placed: [tile]).decorations[0].arrows
            let edges = tile.edges
            guard edges.count == arrows.count else {
                throw Failure("Missing markings. Inflation stopped without changing the board.")
            }
            for (edge, arrow) in zip(edges, arrows) {
                if let old = vertices[edge.a], old.vertexDirection != arrow.vertexDirection ||
                    old.socolarKey != arrow.socolarKey {
                    throw Failure("The tiles disagree on a shared vertex key. Inflation stopped to preserve that defect.")
                }
                if let sign = signs[edge.reversed], sign != -arrow.edgeSign {
                    throw Failure("The tiles disagree on a shared edge arrow. Inflation stopped to preserve that defect.")
                }
                vertices[edge.a] = arrow
                signs[edge] = arrow.edgeSign
            }
        }
    }

    private static func completeWheels(_ tiles: [Tile]) throws -> [Tile] {
        var result = stampfli(tiles)
        // Completing the outermost children can seal a one-tile notch
        // just outside the scaled boundary. Include that face if the
        // input was hole-free and the entire oriented rim agrees.
        try Task.checkCancellation()
        if HoleSolver.holes(in: tiles).isEmpty {
            let board = Patch(result)
            for hole in HoleSolver.holes(in: result) where hole.edges.count <= 6 {
                try Task.checkCancellation()
                let side = hole.edges[0].reversed
                let kinds = Kind.allCases.filter { $0.family == .squareTriangle }
                let rim = Set(hole.edges)
                if let cap = kinds.lazy.flatMap({ board.placements(on: side, kind: $0, strict: true) })
                    .first(where: { Set($0.edges) == rim }) {
                    result.append(cap)
                }
            }
        }
        return result
    }

    static func ordered(_ tiles: [Tile]) -> [Tile] {
        tiles.map { ($0, $0.matchingPose) }.sorted { lhs, rhs in
            let a = lhs.1, b = rhs.1
            if a.origin != b.origin {
                return a.origin.coefficients.lexicographicallyPrecedes(b.origin.coefficients)
            }
            if a.kind != b.kind { return a.kind.rawValue < b.kind.rawValue }
            return a.turn < b.turn
        }.map(\.0)
    }

    /// Exact multiplication by 1 + ζ + ζ⁻¹ or 2 + ζ + ζ⁻¹ respectively.
    static func scaled(_ v: Vertex) -> Vertex {
        let q = v.coefficients
        let (a,b,c,d) = (q[0],q[1],q[2],q[3])
        if v.order == 8 {
            return Vertex(a+b-d, a+b+c, b+c+d, -a+c+d, order: 8)
        }
        return Vertex(2*a+b-d, 2*b+2*a+c, 2*c+b+2*d, 2*d+c-a, order: 12)
    }

    /// Place a complete 18-tile wheel at every inflated vertex. Pick the
    /// even orientation consistently. Adjacent wheels share one side.
    /// Each original triangle leaves one triangle in the gap, each square
    /// leaves a central square with four equilateral caps.
    private static func stampfli(_ tiles: [Tile]) -> [Tile] {
        func e(_ k: Int) -> Vertex { .unit(k, order: 12) }
        var seen = Set<Vertex>()
        var children = [Tile]()
        for tile in tiles {
            for (index, edge) in tile.edges.enumerated() {
                let o = scaled(edge.a)
                if seen.insert(o).inserted {
                    for k in stride(from: 0, to: 12, by: 2) {
                        children.append(Tile(.triangle, at: o, turn: k))
                        children.append(Tile(.triSquare, at: o + e(k), turn: k+1))
                        children.append(Tile(.triangle, at: o + e(k+2), turn: k+1))
                    }
                }
                let k = edge.direction
                if tile.kind == .triSquare && index == 0 {
                    children.append(Tile(.triSquare, at: o + e(k+1) + e(k+2), turn: k))
                }
                if tile.kind == .triSquare || index == 0 {
                    children.append(Tile(.triangle, at: o + e(k) + e(k+1), turn: k+2))
                }
            }
        }
        return children
    }

    // The five original free-tile motifs, frozen at their 0.9.4
    // registrations. A new tile never needs a projection fit.
    private static let isolatedCuts: [Kind: Cut] = [
        .octSquare: Cut(origin: .zero(order: 8), phase: Point(-0.5234313182657928, 0.4442580665491519), m: 1, n: 1),
        .octRhomb: Cut(origin: .zero(order: 8), phase: .zero, m: 1, n: 1),
        .dodecSquare: Cut(origin: .zero(order: 12), phase: .zero, m: 1, n: 2),
        .dodecRhomb: Cut(origin: .zero(order: 12), phase: .zero, m: 1, n: 1),
        .hexagon: Cut(origin: .zero(order: 12), phase: Point(-0.4159709557709163, 0.7076396505093318), m: 1, n: 1)
    ]
    /// Keep the inflation and drawing conventions for the two embeddings
    /// and the two Socolar residues in one place.
    static func gridPhase(_ tiles: [Tile], legacySingle: Bool = false) -> (origin: Vertex, x: CGFloat, y: CGFloat, m: Int, n: Int)? {
        // Old files fitted isolated hexagons and rhombs in their stored
        // orientation. Preserve that original phase when reading them.
        if tiles.count == 1, let tile = tiles.first,
           !legacySingle || tile.kind == .octSquare || tile.kind == .dodecSquare,
           let cut = isolatedCuts[tile.kind] {
            // A physical step ζ rotates the internal phase by ζ³ or ζ⁵.
            let r = Vertex.unit((cut.order / 2 - 1) * tile.turn, order: cut.order).point
            let p = cut.phase
            var (m, n) = (cut.m, cut.n)
            if cut.order == 12 {
                // Multiplication by ζ sends (m,n) to (−n,m) mod 3.
                for _ in 0..<tile.turn { (m, n) = (3 - n, m) }
            }
            return (tile.origin, r.x * p.x - r.y * p.y, r.y * p.x + r.x * p.y, m, n)
        }
        // Preserve the historical anchor convention for examples and
        // unregistered legacy files. Never run this on a placed patch.
        guard !tiles.isEmpty, let cut = Cut.fitting(tiles) else { return nil }
        return (cut.origin, CGFloat(cut.phase.x), CGFloat(cut.phase.y), cut.m, cut.n)
    }

    /// Reuse the projection windows when recovering a decoration on a
    /// single face. Vertices are relative to its first corner.
    static func visitWindows(_ ring: [Vertex], m: Int, n: Int,
                             _ visit: (Int, Double) -> Bool) -> Bool {
        guard let first = ring.first else { return false }
        let cut = Cut(origin: first, phase: .zero, m: m, n: n)
        return ring.allSatisfy { cut.constraints($0, test: visit) }
    }

    typealias Point = SIMD2<Double>
    private static func dot(_ a: Point, _ b: Point) -> Double { a.x * b.x + a.y * b.y }

    /// Ammann–Beenker has a single octagonal window. Socolar has four
    /// windows indexed by two nonzero residues mod 3. See Keskiner & Oktel,
    /// Phys. Rev. B 106, 064207 (2022), Section II.
    struct Cut {
        let origin: Vertex
        let phase: Point
        let m, n: Int
        var stars = [Vertex: [Tile]]()

        var order: Int { origin.order }
        var inflated: Cut {
            if order == 8 {
                return Cut(origin: scaled(origin), phase: (1 - sqrt(2.0)) * phase, m: m, n: n)
            }
            return Cut(origin: scaled(origin), phase: (2 - sqrt(3.0)) * phase, m: 3-m, n: 3-n)
        }

        static let octagon = axes(8)
        static let dodecagon = axes(12)
        static func axes(_ order: Int) -> [Point] {
            (0..<order).map {
                let p = Vertex.unit($0, order: order).point
                return Point(p.x, p.y)
            }
        }
        var normals: [Point] { order == 8 ? Self.octagon : Self.dodecagon }
        var bound: Double { order == 8 ? (1 + sqrt(2.0)) / 2 : (1 + sqrt(3.0)) / 2 }

        /// Apply ζ ↦ ζ³ (order 8) or ζ ↦ ζ⁵ (order 12), then test the
        /// half-planes of this vertex's window. Each constraint on the
        /// translation is phase · normal[direction] < limit.
        func constraints(_ vertex: Vertex, test: (Int, Double) -> Bool) -> Bool {
            let q = (vertex - origin).coefficients
            let (a,b,c,d) = (q[0],q[1],q[2],q[3])
            let normals = normals
            let h = bound
            if order == 8 {
                let s = sqrt(2.0) / 2
                let w = Point(Double(a) - Double(b-d)*s, -Double(c) + Double(b+d)*s)
                return normals.indices.allSatisfy { test($0, h - dot(w, normals[$0])) }
            }
            let i = modulo(m + a - c, 3), j = modulo(n + b - d, 3)
            guard i != 0 && j != 0 else { return false }
            let s = sqrt(3.0) / 2
            let w = Point(Double(2*a+c)/2 - Double(b)*s, Double(2*d+b)/2 - Double(c)*s)
            for k in [0,1,4,5,8,9] {
                let index = (k + ((k % 2 == 0 ? i : j) == 1 ? 6 : 0)) % 12
                if !test(index, h - dot(w, normals[index])) { return false }
            }
            return true
        }

        static func fitting(_ tiles: [Tile]) -> Cut? {
            let vertices = Set(tiles.flatMap(\.vertices))
            let anchor = tiles[0].matchingPose.origin
            let classes = anchor.order == 8 ? [(1,1)] : [(1,1),(1,2),(2,1),(2,2)]
            for (m,n) in classes {
                let trial = Cut(origin: anchor, phase: .zero, m: m, n: n)
                let normals = trial.normals
                var limits = [Double](repeating: 4, count: anchor.order)
                guard vertices.allSatisfy({ vertex in
                    trial.constraints(vertex) { index, value in
                        limits[index] = min(limits[index], value)
                        return value > -4
                    }
                }) else { continue }
                // Clip the possible common shifts by the tightest constraint
                // for each normal. An open window requires a 2D intersection.
                var poly = [Point(-4,-4), Point(4,-4), Point(4,4), Point(-4,4)]
                for (normal, limit) in zip(normals, limits) {
                    guard var a = poly.last else { break }
                    var clipped = [Point]()
                    for b in poly {
                        let u = dot(a, normal) - limit, v = dot(b, normal) - limit
                        if (u < 0) != (v < 0) { clipped.append(a + (b - a) * (u / (u-v))) }
                        if v < 0 { clipped.append(b) }
                        a = b
                    }
                    poly = clipped
                }
                guard poly.count >= 3 else { continue }
                var p = Point.zero
                if !limits.allSatisfy({ $0 > 1e-8 }) {
                    // A generic convex combination avoids placing new child
                    // vertices precisely on a window boundary.
                    var total = 0.0
                    for (i, corner) in poly.enumerated() {
                        let weight = 1 + 0.2 * sin(Double(i + 1))
                        p += corner * weight
                        total += weight
                    }
                    p /= total
                }
                guard zip(normals, limits).allSatisfy({ dot(p, $0) < $1 - 1e-10 }) else { continue }
                var cut = Cut(origin: anchor, phase: p, m: m, n: n)
                if tiles.allSatisfy({ (try? cut.star($0.origin).contains($0.matchingPose)) == true }) {
                    cut.stars.removeAll()
                    return cut
                }
            }
            return nil
        }

        /// Adjacent rays determine the tile between them. A rhomb can
        /// present its acute or obtuse corner at this vertex.
        mutating func star(_ v: Vertex) throws -> [Tile] {
            if let old = stars[v] { return old }
            let normals = normals
            let rays = (0..<order).filter { k in
                constraints(v + .unit(k, order: order)) { dot(phase, normals[$0]) < $1 }
            }
            let failure = Failure("Couldn’t determine the local projection. Try a smaller patch.")
            guard rays.count >= 3 else { throw failure }
            let rhomb: Kind = order == 8 ? .octRhomb : .dodecRhomb
            let square: Kind = order == 8 ? .octSquare : .dodecSquare
            var result = [Tile]()
            for (index,k) in rays.enumerated() {
                let next = rays[(index + 1) % rays.count]
                let span = modulo(next - k, order)
                let face: Tile
                if span == 1 {
                    face = Tile(rhomb, at: v, turn: k)
                } else if span == order / 2 - 1 {
                    face = Tile(rhomb, at: v + .unit(next, order: order), turn: k-1)
                } else if span == order / 4 {
                    face = Tile(square, at: v, turn: k)
                } else if order == 12 && span == 4 {
                    face = Tile(.hexagon, at: v, turn: k)
                } else { throw failure }
                result.append(face.matchingPose)
            }
            stars[v] = result
            return result
        }

        /// Visiting the corners of every included face reaches all cells
        /// intersecting a convex parent, including narrow boundary slivers.
        mutating func flood(from start: Vertex, include: (Tile) -> Bool) throws -> [Tile] {
            var todo = [start], visited = Set([start])
            var tested = Set<Tile>(), faces = [Tile]()
            while let v = todo.popLast() {
                for tile in try star(v) where tested.insert(tile).inserted && include(tile) {
                    faces.append(tile)
                    for point in tile.vertices where visited.insert(point).inserted { todo.append(point) }
                }
            }
            return faces
        }
    }
}
