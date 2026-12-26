import Foundation

public enum Family: String, CaseIterable, Codable, Sendable {
    case rhombs, kites, octagonal, socolar, squareTriangle, boyleC4, boyleF4

    public var order: Int {
        switch self {
        case .rhombs, .kites: return 10
        case .octagonal, .boyleC4: return 8
        case .socolar, .squareTriangle, .boyleF4: return 12
        }
    }

    public var isBoyle: Bool { self == .boyleC4 || self == .boyleF4 }
    public var hasA1Markings: Bool { self == .octagonal || self == .socolar }
    public var isPenrose: Bool { self == .rhombs || self == .kites }
}

public enum Kind: String, CaseIterable, Codable, Sendable {
    case thick, thin, kite, dart
    case octSquare, octRhomb, dodecSquare, dodecRhomb, hexagon, triSquare, triangle
    case c4Square, c4Rhomb, c4Octagon
    case f4Square, f4TriangleA, f4TriangleB, f4Hexagon, f4Dodecagon

    public var family: Family {
        switch self {
        case .thick, .thin: return .rhombs
        case .kite, .dart: return .kites
        case .octSquare, .octRhomb: return .octagonal
        case .dodecSquare, .dodecRhomb, .hexagon: return .socolar
        case .triSquare, .triangle: return .squareTriangle
        case .c4Square, .c4Rhomb, .c4Octagon: return .boyleC4
        case .f4Square, .f4TriangleA, .f4TriangleB, .f4Hexagon, .f4Dodecagon: return .boyleF4
        }
    }

    /// These reflected motifs cannot be obtained just by rotating the same piece.
    public var canMirror: Bool {
        switch self {
        case .c4Rhomb, .f4TriangleA, .f4TriangleB, .f4Square, .f4Hexagon, .f4Dodecagon: return true
        default: return false
        }
    }

    /// Number of rotations for a given face of the tile.
    public var orientationCount: Int {
        switch self {
        case .thick, .thin, .kite, .dart: return 10
        case .triSquare: return 3
        case .triangle: return 4
        case .octSquare, .octRhomb, .c4Square, .c4Rhomb, .c4Octagon: return 8
        case .dodecSquare, .dodecRhomb, .hexagon, .f4Square, .f4TriangleA, .f4TriangleB, .f4Hexagon, .f4Dodecagon: return 12
        }
    }

    /// Star matching, snapping and projection identify equivalent starting
    /// corners of each A1 footprint, including opposite rhomb tips.
    public var matchingOrientationCount: Int {
        switch self {
        case .octRhomb, .dodecRhomb: return family.order / 2
        case .octSquare, .dodecSquare: return family.order / 4
        case .hexagon: return family.order / 6
        default: return orientationCount
        }
    }

    /// Counterclockwise steps (direction, tag). The double arrows on each
    /// Penrose rhomb meet at vertex 0. Unmarked edges have tag 0.
    /// C4 and F4 steps describe the parent face before cutting its corners.
    fileprivate var steps: [(Int, Int)] {
        switch self {
        case .thick: return [(0,-2), (2,-1), (5, 1), (7, 2)]
        case .thin:  return [(0,-2), (4, 1), (5,-1), (9, 2)]
        case .kite:  return [(0, 1), (3,-2), (4, 2), (7,-1)]
        case .dart:  return [(0,-1), (4, 2), (3,-2), (7, 1)]
        case .octSquare, .c4Square: return [(0,0), (2,0), (4,0), (6,0)]
        case .octRhomb, .c4Rhomb: return [(0,0), (1,0), (4,0), (5,0)]
        case .dodecSquare, .triSquare, .f4Square: return [(0,0), (3,0), (6,0), (9,0)]
        case .dodecRhomb: return [(0,0), (1,0), (6,0), (7,0)]
        case .hexagon: return [(0,0), (2,0), (4,0), (6,0), (8,0), (10,0)]
        case .triangle: return [(0,0), (4,0), (8,0)]
        case .f4TriangleA, .f4TriangleB: return [(6,0), (10,0), (2,0)]
        case .f4Hexagon: return [(0,0), (1,0), (4,0), (5,0), (8,0), (9,0)]
        case .c4Octagon, .f4Dodecagon: return []
        }
    }
}

public struct Edge: Hashable, Sendable {
    public let a, b: Vertex
    /// Rhombs use signed arrow multiplicity. Kites and darts use + for T→H,
    /// − for H→T and magnitudes 1 (long) and 2 (short).
    public let tag: Int
    /// Measured counterclockwise in units of 2π/directionOrder. Vertex
    /// tile chords require half-steps on the same lattice as the parent.
    public let direction: Int
    public let directionOrder: Int

    init(a: Vertex, b: Vertex, tag: Int, direction: Int, directionOrder: Int? = nil) {
        self.a = a
        self.b = b
        self.tag = tag
        self.direction = direction
        self.directionOrder = directionOrder ?? a.order
    }

    public var reversed: Edge {
        Edge(a: b, b: a, tag: -tag,
             direction: modulo(direction + directionOrder / 2, directionOrder),
             directionOrder: directionOrder)
    }
}

public struct Tile: Hashable, Codable, Sendable {
    public let kind: Kind
    public let origin: Vertex
    public let turn: Int
    public let mirrored: Bool
    // A generated or imported projection can differ from the free motif.
    // The registration is relative to this tile, never to its neighbors.
    var a1: A1Registration?
    var socolar: SocolarFace?

    public var hasA1Registration: Bool { a1 != nil }
    public var hasExplicitSocolarMarks: Bool { socolar != nil }

    var poseIndex: Int { turn + (mirrored ? kind.orientationCount : 0) }

    public init(_ kind: Kind, at origin: Vertex = .zero, turn: Int = 0, mirrored: Bool = false) {
        self.kind = kind
        self.mirrored = kind.canMirror && mirrored
        let order = kind.family.order
        let pose = modulo(turn, order)
        let canonical = pose % kind.orientationCount
        var start = origin
        if start.order != order {
            let v = origin.coefficients
            start = Vertex(v[0], v[1], v[2], v[3], order: order)
        }
        // A cyclic relabeling preserves the requested physical polygon while
        // making equivalent unmarked poses identical in a Set and on disk.
        if canonical != pose {
            for (offset, _) in kind.steps {
                let direction = modulo(pose + offset, order)
                if direction == canonical { break }
                start = start + .unit(direction, order: order)
            }
        }
        self.origin = start
        self.turn = canonical
    }

    public func translated(by delta: Vertex) -> Tile {
        Tile(kind, at: origin + delta, turn: turn, mirrored: mirrored).carryingMarkings(of: self)
    }

    /// Transfer the original tile's artwork when explicitly moving or rotating it.
    public func carryingMarkings(of source: Tile) -> Tile {
        guard kind == source.kind, source.a1 != nil || source.socolar != nil else { return self }
        var result = self
        result.a1 = source.a1
        result.socolar = source.socolar
        return result
    }

    /// Relabel the same polygon for operations that ignore the tile’s
    /// A1 orientation. Keep the actual pose in saves, undo and previews.
    public var matchingPose: Tile {
        let period = kind.matchingOrientationCount
        guard turn >= period else {
            return a1 == nil && socolar == nil ? self : Tile(kind, at: origin, turn: turn, mirrored: mirrored)
        }
        let corners = vertices
        // Each rhomb half-turn skips two corners, each regular polygon
        // symmetry skips one. The canonical turn starts that many steps back.
        let skip = corners.count * (turn / period) / (kind.orientationCount / period)
        return Tile(kind, at: corners[corners.count - skip], turn: turn % period)
    }

    /// Parent faces have unit sides. A vertex tile has no parent face,
    /// and its origin is the center of the regular polygon.
    public var parentVertices: [Vertex] { parentEdges.map(\.a) }

    public var edges: [Edge] {
        kind.family.isBoyle ? cutEdges : parentEdges
    }

    private var parentEdges: [Edge] {
        var current = origin
        return kind.steps.map { offset, tag in
            let direction = modulo(turn + offset, origin.order)
            let short = kind.family == .kites && abs(tag) == 2
            let step = short
                ? Vertex.unit(direction - 2) + Vertex.unit(direction + 2)
                : Vertex.unit(direction, order: origin.order)
            let edge = Edge(a: current, b: current + step, tag: tag, direction: direction)
            current = edge.b
            return edge
        }
    }

    public var vertices: [Vertex] { edges.map(\.a) }

    public var center: CGPoint {
        let corners = vertices
        let total = corners.reduce(.zero(order: origin.order), +).point
        let n = CGFloat(corners.count)
        return CGPoint(x: total.x / n, y: total.y / n)
    }

    private enum CodingKeys: CodingKey { case kind, origin, turn, mirrored, a1, socolar }

    // Format 3 stores the two hands of the F4 vertex as separate names.
    // Retain that spelling so older readers also restore the correct face.
    private static let flippedVertex = "f4DodecagonB"

    public func encode(to encoder: Encoder) throws {
        var output = encoder.container(keyedBy: CodingKeys.self)
        let flipped = kind == .f4Dodecagon && mirrored
        try output.encode(flipped ? Self.flippedVertex : kind.rawValue, forKey: .kind)
        try output.encode(origin, forKey: .origin)
        try output.encode(turn, forKey: .turn)
        try output.encodeIfPresent(a1, forKey: .a1)
        try output.encodeIfPresent(socolar, forKey: .socolar)
        if mirrored && !flipped { try output.encode(true, forKey: .mirrored) }
    }

    public init(from decoder: Decoder) throws {
        let input = try decoder.container(keyedBy: CodingKeys.self)
        let name = try input.decode(String.self, forKey: .kind)
        let flipped = name == Self.flippedVertex
        guard let kind = flipped ? Kind.f4Dodecagon : Kind(rawValue: name) else {
            throw DecodingError.dataCorruptedError(forKey: .kind, in: input,
                debugDescription: "Unknown tile kind \(name)")
        }
        let origin = try input.decode(Vertex.self, forKey: .origin)
        guard origin.order == kind.family.order else {
            throw DecodingError.dataCorruptedError(forKey: .origin, in: input,
                debugDescription: "Tile and origin use different lattices")
        }
        let mirrored = try input.decodeIfPresent(Bool.self, forKey: .mirrored) ?? false
        self.init(kind, at: origin, turn: try input.decode(Int.self, forKey: .turn),
                  mirrored: flipped || mirrored)
        if let registration = try input.decodeIfPresent(A1Registration.self, forKey: .a1) {
            guard registration.valid(for: kind.family) else {
                throw DecodingError.dataCorruptedError(forKey: .a1, in: input,
                    debugDescription: "Invalid tile-local A1 registration")
            }
            a1 = registration
        }
        if let face = try input.decodeIfPresent(SocolarFace.self, forKey: .socolar) {
            guard a1 == nil, face.valid(for: kind) else {
                throw DecodingError.dataCorruptedError(forKey: .socolar, in: input,
                    debugDescription: "Invalid or conflicting Socolar face and vertex claims")
            }
            socolar = face
        }
    }
}

extension Family {
    /// The measured cuts are approximated in Z[ζ] so that a face and
    /// vertex tile share identical vertices at every orientation.
    /// 4059 − 2870√2 ≈ 0.207076 and 6376 − 3681√3 ≈ 0.320977.
    private static let c4Rays = Vertex.radialOffsets(order: 8, integer: 4059, radical: -2870)
    private static let f4Rays = Vertex.radialOffsets(order: 12, integer: 6376, radical: -3681)

    fileprivate var cutRays: [Vertex] {
        switch self {
        case .boyleC4: return Self.c4Rays
        case .boyleF4: return Self.f4Rays
        default: return []
        }
    }

    public var vertexRadius: CGFloat { cutRays.first?.point.x ?? 0 }
}

extension Tile {
    private var cutEdges: [Edge] {
        let n = origin.order, rays = kind.family.cutRays
        let sides = parentEdges
        func edge(_ a: Vertex, _ b: Vertex, _ index: Int) -> Edge {
            Edge(a: a, b: b, tag: 0, direction: modulo(index, 2*n), directionOrder: 2*n)
        }

        if sides.isEmpty {
            // A regular vertex polygon, starting at the rotated +x ray.
            return (0..<n).map { i in
                let k = (i + turn) % n
                return edge(origin + rays[k], origin + rays[(k + 1) % n], 2*k + 1 + n/2)
            }
        }

        var result = [Edge]()
        // The sum of interior angles is (sides.count − 2)π.
        result.reserveCapacity(sides.count + (sides.count - 2) * (n/2))
        for (i, side) in sides.enumerated() {
            var k = side.reversed.direction
            result.append(edge(side.a + rays[side.direction], side.b + rays[k], 2*side.direction))
            // Walk clockwise around the omitted vertex tile. Each cut
            // chord reverses one edge of its counterclockwise boundary.
            let next = sides[(i + 1) % sides.count].direction
            while k != next {
                let j = (k + n - 1) % n
                result.append(edge(side.b + rays[k], side.b + rays[j], 2*k - 1 - n/2))
                k = j
            }
        }
        return result
    }
}
