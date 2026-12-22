import Foundation

public enum Family: String, CaseIterable, Codable, Sendable {
    case rhombs, kites, octagonal, socolar, squareTriangle

    public var order: Int {
        switch self {
        case .rhombs, .kites: return 10
        case .octagonal: return 8
        case .socolar, .squareTriangle: return 12
        }
    }

    public var isPenrose: Bool { self == .rhombs || self == .kites }
}

public enum Kind: String, CaseIterable, Codable, Sendable {
    case thick, thin, kite, dart
    case octSquare, octRhomb, dodecSquare, dodecRhomb, hexagon, triSquare, triangle

    public var family: Family {
        switch self {
        case .thick, .thin: return .rhombs
        case .kite, .dart: return .kites
        case .octSquare, .octRhomb: return .octagonal
        case .dodecSquare, .dodecRhomb, .hexagon: return .socolar
        case .triSquare, .triangle: return .squareTriangle
        }
    }

    /// Number of distinct orientations, including decorations.
    public var orientationCount: Int {
        switch self {
        case .thick, .thin, .kite, .dart: return 10
        case .octSquare, .hexagon: return 2
        case .dodecSquare, .triSquare: return 3
        case .octRhomb, .triangle: return 4
        case .dodecRhomb: return 6
        }
    }

    /// Counterclockwise steps (direction, tag). The double arrows on each
    /// Penrose rhomb meet at vertex 0. Unmarked edges have tag 0.
    fileprivate var steps: [(Int, Int)] {
        switch self {
        case .thick: return [(0,-2), (2,-1), (5, 1), (7, 2)]
        case .thin:  return [(0,-2), (4, 1), (5,-1), (9, 2)]
        case .kite:  return [(0, 1), (3,-2), (4, 2), (7,-1)]
        case .dart:  return [(0,-1), (4, 2), (3,-2), (7, 1)]
        case .octSquare: return [(0,0), (2,0), (4,0), (6,0)]
        case .octRhomb: return [(0,0), (1,0), (4,0), (5,0)]
        case .dodecSquare, .triSquare: return [(0,0), (3,0), (6,0), (9,0)]
        case .dodecRhomb: return [(0,0), (1,0), (6,0), (7,0)]
        case .hexagon: return [(0,0), (2,0), (4,0), (6,0), (8,0), (10,0)]
        case .triangle: return [(0,0), (4,0), (8,0)]
        }
    }
}

public struct Edge: Hashable, Sendable {
    public let a, b: Vertex
    /// Rhombs use signed arrow multiplicity. Kites and darts use + for T→H,
    /// − for H→T and magnitudes 1 (long) and 2 (short).
    public let tag: Int
    public let direction: Int

    public var reversed: Edge {
        Edge(a: b, b: a, tag: -tag, direction: modulo(direction + a.order / 2, a.order))
    }
}

public struct Tile: Hashable, Codable, Sendable {
    public let kind: Kind
    public let origin: Vertex
    public let turn: Int

    public init(_ kind: Kind, at origin: Vertex = .zero, turn: Int = 0) {
        self.kind = kind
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
        Tile(kind, at: origin + delta, turn: turn)
    }

    public var edges: [Edge] {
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

    public init(from decoder: Decoder) throws {
        let input = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try input.decode(Kind.self, forKey: .kind)
        let origin = try input.decode(Vertex.self, forKey: .origin)
        guard origin.order == kind.family.order else {
            throw DecodingError.dataCorruptedError(forKey: .origin, in: input,
                debugDescription: "Tile and origin use different lattices")
        }
        self.init(kind, at: origin, turn: try input.decode(Int.self, forKey: .turn))
    }
}
