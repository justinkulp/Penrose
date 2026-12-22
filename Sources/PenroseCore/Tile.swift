import Foundation

public enum Family: String, CaseIterable, Codable, Sendable {
    case rhombs, kites
}

public enum Kind: String, CaseIterable, Codable, Sendable {
    case thick, thin, kite, dart

    public var family: Family {
        self == .thick || self == .thin ? .rhombs : .kites
    }

    /// Counterclockwise steps (direction, tag). The first two edges of each
    /// rhomb have directions 0 and 2 or 4. The double arrows meet at vertex 0.
    fileprivate var steps: [(Int, Int)] {
        switch self {
        case .thick: return [(0,-2), (2,-1), (5, 1), (7, 2)]
        case .thin:  return [(0,-2), (4, 1), (5,-1), (9, 2)]
        case .kite:  return [(0, 1), (3,-2), (4, 2), (7,-1)]
        case .dart:  return [(0,-1), (4, 2), (3,-2), (7, 1)]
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
        Edge(a: b, b: a, tag: -tag, direction: mod10(direction + 5))
    }
}

public struct Tile: Hashable, Codable, Sendable {
    public let kind: Kind
    public let origin: Vertex
    public let turn: Int

    public init(_ kind: Kind, at origin: Vertex = .zero, turn: Int = 0) {
        self.kind = kind
        self.origin = origin
        self.turn = mod10(turn)
    }

    public func translated(by delta: Vertex) -> Tile {
        Tile(kind, at: origin + delta, turn: turn)
    }

    public var edges: [Edge] {
        var current = origin
        return kind.steps.map { offset, tag in
            let direction = mod10(turn + offset)
            let short = kind.family == .kites && abs(tag) == 2
            let step = short
                ? Vertex.unit(direction - 2) + Vertex.unit(direction + 2)
                : Vertex.unit(direction)
            let edge = Edge(a: current, b: current + step, tag: tag, direction: direction)
            current = edge.b
            return edge
        }
    }

    public var vertices: [Vertex] { edges.map(\.a) }

    public var center: CGPoint {
        let total = vertices.reduce(.zero, +).point
        return CGPoint(x: total.x / 4, y: total.y / 4)
    }

    public init(from decoder: Decoder) throws {
        let input = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(input.decode(Kind.self, forKey: .kind),
                      at: input.decode(Vertex.self, forKey: .origin),
                      turn: input.decode(Int.self, forKey: .turn))
    }
}
