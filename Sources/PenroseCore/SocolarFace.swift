import Foundation

/// The six directed faces of Socolar, Fig. 1(c), with the Fig. 5 sectors.
/// Start at the arrow source, using the acute + sector on a rhomb.
/// The indexing of each corner is relative to this normalized first edge.
enum SocolarGlyph: String, CaseIterable, Codable, Sendable {
    case squareA, squareB, rhombA, rhombB, hexA, hexB

    var kind: Kind {
        switch self {
        case .squareA, .squareB: return .dodecSquare
        case .rhombA, .rhombB: return .dodecRhomb
        case .hexA, .hexB: return .hexagon
        }
    }

    /// Printed signs along the CCW boundary, opposite OriginalArrow.edgeSign.
    var signs: [Int] {
        switch self {
        case .squareA, .squareB: return [-1, -1, 1, 1]
        case .rhombA, .rhombB: return [-1, 1, -1, 1]
        case .hexA, .hexB: return [-1, -1, -1, 1, 1, 1]
        }
    }

    var sectors: [String] {
        switch self {
        case .squareA: return ["0-0", "0-0", "0+0", "0+0"]
        case .squareB: return ["0+0", "0-0", "0-0", "0+0"]
        case .rhombA: return ["+", "-0+0+", "-", "-0-0+"]
        case .rhombB: return ["+", "-0-0+", "-", "-0+0+"]
        case .hexA: return ["-0-0", "0+0+", "-0-0", "0+0+", "-0-0", "0+0+"]
        case .hexB: return ["0+0+", "-0-0", "0+0+", "-0-0", "0+0+", "-0-0"]
        }
    }

    static let word = Array("0-0+0+0+0-0-")

    /// Key rotations which reproduce the occupied sectors, before any
    /// explicit marks are applied. Adjacent sectors need a common key.
    static func compatible(_ sector: String, direction: Int) -> [Int] {
        (0..<12).filter { key in
            sector.enumerated().allSatisfy { offset, symbol in
                word[modulo(direction + offset - key, 12)] == symbol
            }
        }
    }

    private static let domains = Dictionary(uniqueKeysWithValues: allCases.map { glyph in
        (glyph, zip(glyph.sectors, Tile(glyph.kind).edges).map { text, edge in
            compatible(text, direction: edge.direction)
        })
    })

    var allowed: [[Int]] { Self.domains[self]! }
}

/// The directed plate and explicit claims contributed to the vertices by
/// this face. Keep local claims, including disagreements, for copy and undo.
/// LocalMarkings intersects them at each occupied vertex after every edit.
struct SocolarFace: Codable, Hashable, Sendable {
    let glyph: SocolarGlyph
    let keys: [Int] // full-key rotations relative to the first directed edge

    func valid(for kind: Kind) -> Bool {
        let domain = glyph.allowed
        return glyph.kind == kind && keys.count == domain.count &&
            zip(domain, keys).allSatisfy { $0.contains($1) }
    }

    /// The three triangle spokes are s, s+4, s+8. The old sink label
    /// equals 2*(s-1)+1 mod 8. The full key removes the remaining choice.
    func arrows(turn: Int) -> [OriginalArrow] {
        let sectors = glyph.sectors, signs = glyph.signs
        return Tile(glyph.kind, turn: turn).edges.enumerated().map { i, edge in
            let key = (turn + keys[i]) % 12
            let spoke = edge.direction + (sectors[i].first == "0" ? 0 : 1)
            let offset = modulo(key - (spoke - 1), 4) == 1 ? 9 : 11
            let sink = 2 * modulo(key - offset, 12) + 1
            return OriginalArrow(edgeSign: -signs[i], vertexDirection: sink, socolarKey: key)
        }
    }

    /// All formal refinements of the six printed faces. Each is a local
    /// choice. Occupied neighbors, including point contacts, constrain it.
    static let all: [Self] = SocolarGlyph.allCases.flatMap { glyph in
        let combinations = glyph.allowed.reduce([[Int]()]) { partial, domain in
            partial.flatMap { prefix in domain.map { prefix + [$0] } }
        }
        return combinations.map { Self(glyph: glyph, keys: $0) }
    }

    /// Normalize a caller's cyclic numbering while retaining every mark.
    static func identify(_ edges: [Edge], kind: Kind, signs: [Int], keys: [Int],
                         sectors: [String]?) -> (face: Self, start: Int)? {
        let n = edges.count
        guard kind.family == .socolar, keys.count == n, signs.count == n,
              sectors == nil || sectors?.count == n, keys.allSatisfy({ (0..<12).contains($0) }) else { return nil }
        var match: (Self, Int)?
        for start in edges.indices where signs[start] == -1 && signs[(start+n-1)%n] == 1 {
            // A rhomb's normalized first corner must be acute.
            if kind == .dodecRhomb && !start.isMultiple(of: 2) { continue }
            let order = edges.indices.map { (start + $0) % n }
            let turn = edges[start].direction
            let normalized = order.map { modulo(keys[$0] - turn, 12) }
            for glyph in SocolarGlyph.allCases where glyph.kind == kind {
                guard glyph.signs == order.map({ signs[$0] }) else { continue }
                if let sectors, glyph.sectors != order.map({ sectors[$0] }) { continue }
                let face = Self(glyph: glyph, keys: normalized)
                guard face.valid(for: kind) else { continue }
                guard match == nil else { return nil }
                match = (face, start)
            }
        }
        return match
    }
}

public extension Tile {
    /// Construct the uniquely specified face in the supplied footprint.
    /// The signs are the printed CCW arrows (-OriginalArrow.edgeSign).
    /// Keys are absolute rotations in 30° steps, indexed by footprint.edges.
    static func socolarFace(on footprint: Tile, signs: [Int], keys: [Int],
                            sectors: [String]? = nil) -> Tile? {
        guard footprint.kind.family == .socolar else { return nil }
        let edges = footprint.edges
        guard let (face, start) = SocolarFace.identify(edges, kind: footprint.kind, signs: signs,
                                                       keys: keys, sectors: sectors) else { return nil }
        let first = edges[start]
        return SocolarSubstitution.tile(face, at: first.a, turn: first.direction)
    }

    /// Read the actual sector at each corner, in this tile's edge order.
    var socolarSectors: [String]? {
        guard kind.family == .socolar else { return nil }
        if let socolar { return socolar.glyph.sectors }
        let arrows = AmmannGrid(placed: [self]).decorations[0].arrows
        guard let (face, start) = SocolarFace.identify(edges, kind: kind, signs: arrows.map({ -$0.edgeSign }),
                                                       keys: arrows.compactMap(\.socolarKey), sectors: nil) else { return nil }
        let sectors = face.glyph.sectors
        return sectors.indices.map { sectors[modulo($0 - start, sectors.count)] }
    }
}
