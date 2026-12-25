import Foundation

public extension Vertex {
    /// Multiplication by φ = ζ + ζ⁻¹ = 1 + ζ² − ζ³.
    var timesPhi: Vertex {
        let n = coefficients
        return Vertex(n[0] + n[1] - n[3], n[2] + n[3], n[0] + n[1], n[2] + n[3] - n[0])
    }

    var overPhi: Vertex { timesPhi - self }
}

/// The unit conversion A11 and the φ-scaled conversion A17. Each forward
/// map completes the reflected mate of every half tile, even at a free edge.
/// Thus inflation covers the scaled patch and can extend beyond its boundary.
public enum TilingTransform: Sendable {
    case convert, inflate, scaled

    /// Use this entry point before committing an inflation. The geometric
    /// transform alone cannot convey a disagreement with the source markings.
    public static func inflationPreview(_ tiles: [Tile]) throws -> (tiles: [Tile], warning: String?) {
        let family = tiles.first?.kind.family
        guard family == .octagonal || family == .socolar else {
            return (try TilingTransform.inflate.apply(to: tiles), nil)
        }
        try TilingTransform.inflate.validate(tiles, input: true)
        let preview = try OtherTilings.inflationPreview(tiles)
        try TilingTransform.inflate.validate(preview.tiles)
        return preview
    }

    public func apply(to tiles: [Tile]) throws -> [Tile] {
        guard let family = tiles.first?.kind.family else {
            throw Failure("Place some tiles first.")
        }
        if self == .convert && !family.isPenrose {
            // This convenience API has no confirmation channel. Callers
            // that can show an uncertain result use BoyleConversion directly.
            let result = try BoyleConversion.convert(tiles)
            if let warning = result.warning { throw Failure(warning) }
            return result.tiles
        }
        try validate(tiles, input: true)
        switch (self, family) {
        case (.convert, .rhombs):
            return try asKites(tiles)
        case (.convert, .kites):
            return try recoverRhombs(tiles)
        case (.scaled, .kites):
            return try scaledRhombs(tiles)
        case (.scaled, .rhombs):
            throw Failure("Use the scaled conversion on a kite and dart patch.")
        case (.inflate, .rhombs):
            return try scaledRhombs(asKites(tiles))
        case (.inflate, .kites):
            return try asKites(scaledRhombs(tiles))
        case (.inflate, _):
            let result = try OtherTilings.inflate(tiles)
            try validate(result)
            return result
        default:
            throw Failure("Use the scaled conversion on a kite and dart patch.")
        }
    }

    /// A11. The two double arrows of a thick rhomb meet at the dart head.
    /// A single arrow is the kite's long-T to short-T axis, at turn + 1.
    private func asKites(_ rhombs: [Tile]) throws -> [Tile] {
        var result = [Tile]()
        for tile in rhombs {
            if tile.kind == .thick {
                result.append(Tile(.dart, at: tile.origin, turn: tile.turn))
            }
            for edge in tile.edges where abs(edge.tag) == 1 {
                let axis = edge.tag > 0 ? edge : edge.reversed
                result.append(Tile(.kite, at: axis.a, turn: axis.direction - 1))
            }
        }
        return try checkedUnion(result)
    }

    /// Inverse A11. Darts determine their entire thick rhomb. Two kites
    /// sharing a short side determine a thin one. An exposed half-kite can
    /// belong to either kind of rhomb, so omit it instead of guessing.
    private func recoverRhombs(_ kites: [Tile]) throws -> [Tile] {
        var result = [Tile]()
        var shortSides = Set<Edge>()
        for tile in kites {
            if tile.kind == .dart {
                result.append(Tile(.thick, at: tile.origin, turn: tile.turn))
            } else {
                for edge in tile.edges where abs(edge.tag) == 2 {
                    let diagonal = edge.tag < 0 ? edge : edge.reversed // H → T
                    if !shortSides.insert(diagonal).inserted {
                        result.append(Tile(.thin, at: diagonal.a, turn: diagonal.direction - 2))
                    }
                }
            }
        }
        guard !result.isEmpty else {
            throw Failure("No complete rhomb. Add a dart or join two kites along a short edge.")
        }
        try validate(result)
        // A dart also forces two half-kites. Check their completions against
        // all original kites, including those omitted at the boundary.
        _ = try checkedUnion(kites + asKites(result))
        return result
    }

    /// A17. Each long T→H edge becomes the long diagonal of a thick
    /// rhomb. The short T of a kite becomes the double head of a thin one.
    private func scaledRhombs(_ kites: [Tile]) throws -> [Tile] {
        var result = [Tile]()
        for tile in kites {
            if tile.kind == .kite {
                result.append(Tile(.thin, at: tile.vertices[2].timesPhi, turn: tile.turn + 4))
            }
            for edge in tile.edges where abs(edge.tag) == 1 {
                let diagonal = edge.tag > 0 ? edge : edge.reversed
                result.append(Tile(.thick, at: diagonal.a.timesPhi, turn: diagonal.direction - 1))
            }
        }
        return try checkedUnion(result)
    }

    /// Adjacent parents can prescribe the very same marked child.
    private func checkedUnion(_ proposals: [Tile]) throws -> [Tile] {
        var seen = Set<Tile>()
        let result = proposals.filter { seen.insert($0).inserted }
        try validate(result)
        return result
    }

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private func validate(_ tiles: [Tile], input: Bool = false) throws {
        try Task.checkCancellation()
        let family = tiles.first?.kind.family
        if family?.isPenrose == false {
            let patch = Patch(tiles)
            guard tiles.allSatisfy({ $0.kind.family == family }),
                  patch.incompatibleStars.isEmpty else {
                throw Failure(input ? "Resolve the incompatible vertex stars first." :
                              "The inflated patch has an incompatible vertex star.")
            }
            if family?.hasA1Markings == true {
                if !patch.mismatchedVertices.isEmpty {
                    throw Failure("The tiles disagree on a shared vertex key. Inflation stopped to preserve that defect.")
                }
                if !patch.mismatchedEdges.isEmpty {
                    throw Failure("A shared edge has conflicting arrows or A1 lines. Inflation stopped to preserve that defect.")
                }
            }
        }
        var cells = [SIMD2<Int>: [(Tile, CGPoint)]]()
        for (i, tile) in tiles.enumerated() {
            if i.isMultiple(of: 128) { try Task.checkCancellation() }
            guard tile.kind.family == family else {
                throw Failure("Transform one tile family at a time.")
            }
            // Use the document decoder's range before doing any arithmetic.
            // Even the next φ multiplication then needs at most 51 bits.
            guard tile.origin.coefficients.allSatisfy({ $0.magnitude <= 1 << 48 }) else {
                throw Failure("The transformed coordinates exceed the supported range.")
            }

            // Each tile fits inside a unit disk about its vertex mean. A
            // three-unit cell leaves room for floating-point projection error.
            // Only exact Patch predicates decide contacts and markings.
            let p = tile.center
            let cell = SIMD2(Int(floor(p.x / 3)), Int(floor(p.y / 3)))
            let singleton = Patch([tile])
            for i in -1...1 {
                for j in -1...1 {
                    guard let neighbors = cells[cell &+ SIMD2(i, j)] else { continue }
                    for (other, q) in neighbors {
                        let dx = p.x - q.x, dy = p.y - q.y
                        if dx * dx + dy * dy > 9 { continue }
                        if singleton.check(other) == .legal { continue }
                        throw Failure(input
                            ? "Fix mismatched or overlapping tiles before transforming."
                            : "The required boundary tiles would overlap or have conflicting marks.")
                    }
                }
            }
            cells[cell, default: []].append((tile, p))
        }
    }
}
