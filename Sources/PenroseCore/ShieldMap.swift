import Foundation

/// Socolar vertices are the centroids of the triangles in the shield tiling.
/// Work with untrimmed parents. The decoration solver cuts the corners later.
/// In F4 coordinates a Socolar step is α = (1+ζ)/√3, ζ = exp(iπ/6).
enum ShieldMap {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func convert(_ tiles: [Tile], grid: AmmannGrid? = nil) throws -> (tiles: [Tile], note: String?) {
        if tiles.first?.kind.family == .boyleF4 { return try socolar(tiles) }
        return try shield(tiles, grid: grid)
    }

    private static func e(_ k: Int) -> Vertex { .unit(k, order: 12) }

    /// A spoke from a triangle center to a corner is ζ^d/√3.
    /// An outgoing edge k has one common corner with the next triangle,
    /// either at spoke k or k+1. The other end sees it at k+7 or k+6.
    private static func directions(from seed: Vertex, spoke: Int, graph: [Vertex: [Edge]]) -> [Vertex: Int]? {
        var queue = [seed], next = 0
        var directions = [seed: spoke % 4]
        while next < queue.count {
            let v = queue[next]
            next += 1
            guard let d = directions[v] else { return nil }
            for side in graph[v] ?? [] {
                let k = side.direction
                guard modulo(d - k, 4) <= 1 else { return nil }
                let other = modulo(2*k + 7 - d, 4)
                if let old = directions[side.b] {
                    guard old == other else { return nil }
                } else {
                    directions[side.b] = other
                    queue.append(side.b)
                }
            }
        }
        return directions
    }

    /// Three times a corner, before translating to the integral lattice.
    private static func triple(_ v: Vertex, _ d: Int) -> Vertex {
        let shifted = v + v.rotated(by: 1)
        return shifted.rotated(by: 1) + shifted.rotated(by: -1) + e(d-1) + e(d+1)
    }

    /// A free patch can occupy any lattice coset. Keep its displacement below
    /// 0.001 edge units by multiplying the remainder by (2−√3)^6 ≡ 1 mod 3.
    /// One exact translation per component, never per-corner rounding.
    private static func correction(_ v: Vertex) -> Vertex {
        let m = v.coefficients.map { modulo($0 + 1, 3) - 1 }
        var remainder = Vertex(m[0], m[1], m[2], m[3], order: 12)
        for _ in 0..<6 {
            remainder = remainder + remainder - remainder.rotated(by: 1) - remainder.rotated(by: -1)
        }
        return remainder
    }

    /// Place the dual triangles first, one per distinct Socolar vertex.
    static func triangleOrder(_ tiles: [Tile]) -> [Vertex] {
        var seen = Set<Vertex>()
        return tiles.flatMap(\.vertices).filter { seen.insert($0).inserted }
    }

    private static func shield(_ tiles: [Tile], grid: AmmannGrid?) throws -> ([Tile], String?) {
        var graph = [Vertex: [Edge]]()
        let vertices = triangleOrder(tiles)
        var preferredSpokes = [Vertex: Int]()
        for (index, tile) in tiles.enumerated() {
            if let arrows = grid?.decorations[index].arrows {
                for (v, mark) in zip(tile.vertices, arrows) {
                    preferredSpokes[v] = ((mark.vertexDirection + 1) / 2) % 4
                }
            }
            for side in tile.edges {
                graph[side.a, default: []].append(side)
                graph[side.b, default: []].append(side.reversed)
            }
        }
        var directionsByVertex = [Vertex: Int](), offsets = [Vertex: Vertex]()
        var ambiguous = false
        for v in vertices where directionsByVertex[v] == nil {
            guard let k = graph[v]?.first?.direction else { continue }
            let options = [k, k+1].compactMap { directions(from: v, spoke: $0, graph: graph) }
            let fitted = options.first { $0[v] == preferredSpokes[v] }
            guard let solution = fitted ?? options.first, let d = solution[v] else {
                throw Failure("The Socolar edges require incompatible triangle orientations. Try a smaller patch around the defect.")
            }
            ambiguous = ambiguous || options.count > 1
            let offset = correction(triple(v, d))
            for (vertex, direction) in solution {
                directionsByVertex[vertex] = direction
                offsets[vertex] = offset
            }
        }

        var faces = [Tile](), triangles = [Vertex: Set<Vertex>]()
        for v in vertices {
            guard let d = directionsByVertex[v], let offset = offsets[v] else {
                throw Failure("Missing triangle orientation.")
            }
            let c = (triple(v, d) - offset).coefficients
            guard c.allSatisfy({ $0 % 3 == 0 }) else { throw Failure("Inconsistent triangle lattice.") }
            let corner = Vertex(c[0]/3, c[1]/3, c[2]/3, c[3]/3, order: 12)
            let triangle = Tile(.f4TriangleA, at: corner, turn: d-1)
            faces.append(triangle)
            triangles[v] = Set(triangle.parentVertices)
        }

        // Rhombs correspond to pairs of adjoining triangles. The other two
        // faces have a central polygon with one corner per source side.
        for tile in tiles where tile.kind != .dodecRhomb {
            let corners = tile.edges.compactMap { side in
                triangles[side.a]?.intersection(triangles[side.b] ?? []).first
            }
            let kind: Kind = tile.kind == .hexagon ? .f4Hexagon : .f4Square
            guard corners.count == tile.edges.count else { throw Failure("Incomplete F4 corner cycle.") }
            let polygon = Set(corners)
            let parent = corners.prefix(2).lazy.flatMap { start in
                (0..<12).lazy.map { Tile(kind, at: start, turn: $0) }
            }.first { Set($0.parentVertices) == polygon }
            guard let parent else { throw Failure("No F4 parent fits these triangle corners.") }
            faces.append(parent)
        }
        return (faces, ambiguous ? "A hexagon admits two shield orientations. One is shown." : nil)
    }

    /// β = 1/α = 1+ζ−2ζ²+ζ³. Also β/√3 = ζ²−ζ³.
    private static func base(_ p: Vertex) -> Vertex {
        let q = p.rotated(by: 2)
        return p + p.rotated(by: 1) - q - q + p.rotated(by: 3)
    }

    /// Socolar vertex of a triangle whose center lies along ray k from v.
    private static func center(_ v: Vertex, _ k: Int) -> Vertex {
        base(v) + e(k+2) - e(k+3)
    }

    /// Inverse coordinates used by both the face map and its marking checks.
    static func triangleCenter(_ tile: Tile) -> Vertex {
        center(tile.origin, tile.turn + 7)
    }

    static func parentFace(_ tile: Tile) -> Tile {
        let square = tile.kind == .f4Square
        return Tile(square ? .dodecSquare : .hexagon,
                    at: center(tile.origin, tile.turn - 1),
                    turn: tile.turn + (square ? 1 : 0))
    }

    private static func socolar(_ tiles: [Tile]) throws -> ([Tile], String?) {
        var vertices = Set<Vertex>(), sides = Set<Edge>(), faces = [Tile]()
        var pairs = [Edge](), incomplete = 0
        for tile in tiles {
            switch tile.kind {
            case .f4TriangleA, .f4TriangleB:
                vertices.insert(triangleCenter(tile))
                let corners = tile.parentVertices
                for i in 0..<3 {
                    let edge = Edge(a: corners[i], b: corners[(i+1)%3], tag: 0,
                                    direction: (tile.turn + 6 + 4*i) % 12)
                    if sides.contains(edge.reversed) { pairs.append(edge) }
                    sides.insert(edge)
                }
            case .f4Square, .f4Hexagon:
                // First S vertex lies across the first side of the parent.
                faces.append(parentFace(tile))
            default: break
            }
        }
        let completed = faces.filter { !vertices.isSuperset(of: $0.vertices) }.count
        for side in pairs {
            let rhomb = Tile(.dodecRhomb, at: center(side.a, side.direction+6), turn: side.direction-1)
            if vertices.isSuperset(of: rhomb.vertices) { faces.append(rhomb) }
            else { incomplete += 1 }
        }
        guard !faces.isEmpty else {
            throw Failure("Add a square, shield or all four triangles around a Socolar rhomb.")
        }
        var notes = [String]()
        if completed > 0 { notes.append("Completed outlines for \(completed) square or hexagon faces with missing triangles.") }
        if incomplete > 0 { notes.append("Omitted \(incomplete) possible rhomb\(incomplete == 1 ? "" : "s") with missing tip triangles.") }
        if !Set(faces.flatMap(\.vertices)).isSuperset(of: vertices) {
            notes.append("Some triangle centers have no complete Socolar face.")
        }
        return (faces, notes.isEmpty ? nil : notes.joined(separator: " "))
    }
}
