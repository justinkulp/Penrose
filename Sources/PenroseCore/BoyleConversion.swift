import Foundation

/// Faithful finite conversion. Partial results carry explicit warnings and
/// may be used for detached inspection while preserving the original.
public enum BoyleConversion {
    public struct Result: Sendable {
        public let tiles: [Tile]
        public let note: String?
        public let warning: String?
        /// Source records whose complete markings cannot be recovered from
        /// the target alone. Do not infer their absence in a linked source.
        public let omitted: [Tile]
        /// Common translation from Socolar source to returned Socolar board.
        public let shift: Vertex
    }

    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// Defect mode permits drawing incompatible tiles. Neither mode grants
    /// permission to replace an existing disagreement with a different fit.
    public static func convert(_ tiles: [Tile], strict: Bool = true) throws -> Result {
        try convert(tiles, checkReturn: true)
    }

    private static func convert(_ tiles: [Tile], checkReturn: Bool) throws -> Result {
        try Task.checkCancellation()
        guard let family = tiles.first?.kind.family,
              tiles.allSatisfy({ $0.kind.family == family }) else {
            throw Failure("Choose a nonempty patch of one family.")
        }
        try checkGeometry(tiles)
        try checkContacts(tiles, source: true)
        let result: [Tile]
        var move = Vertex.zero(order: family.order)
        var warnings = [String](), notes = [String](), omitted = [Tile]()
        switch family {
        case .octagonal:
            result = try OctagonalMap.cut(tiles)
        case .boyleC4:
            (result, warnings) = try OctagonalMap.recover(tiles)
        case .socolar:
            (result, move, warnings) = try ShieldMap.shield(tiles)
        case .boyleF4:
            (result, warnings, notes) = try ShieldMap.recover(tiles)
        default:
            throw Failure("Choose Ammann–Beenker, Boyle’s C4, Socolar or Boyle’s F4.")
        }
        try checkGeometry(result)
        try checkContacts(result, source: false)
        // Empirical red-gap alignment is a diagnostic only. It never chooses
        // or removes a discrete marking, including at incomplete rims.
        if family.isBoyle {
            let lines = ConversionLines(boyle: tiles)
            let unmatched = result.filter { !lines.matches($0) }.count
            if unmatched > 0 {
                notes.append("The empirical red-gap comparison is unresolved on \(unmatched) faces.")
            }
        }
        if checkReturn {
            let returned: Result?
            do {
                returned = try convert(result, checkReturn: false)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                guard !warnings.isEmpty else { throw error }
                warnings.append("The partial return could not be verified. " + error.localizedDescription)
                omitted = tiles
                returned = nil
            }
            if let back = returned {
                if let warning = back.warning { warnings.append("Return check. " + warning) }
                let actual = back.tiles
                let expected = tiles.map { $0.translated(by: move) }
                if family.isBoyle {
                    let available = Set(actual)
                    omitted = tiles.filter { !available.contains($0) }
                } else {
                    var lookup = [Tile: Tile]()
                    for t in actual { lookup[t.matchingPose] = t }
                    for (i, t) in expected.enumerated() {
                        try Task.checkCancellation()
                        guard let recovered = lookup[t.matchingPose] else {
                            omitted.append(tiles[i])
                            continue
                        }
                        guard AmmannGrid.sameMarkedTile(t, recovered) else {
                            throw Failure("The return trip disagrees with a supplied edge sign, vertex key or A₁ marking.")
                        }
                    }
                }
                let added = actual.count - (tiles.count - omitted.count)
                if !omitted.isEmpty || added != 0 {
                    func quantity(_ n: Int) -> String { n == 1 ? "1 marked piece" : "\(n) marked pieces" }
                    var changes = [String]()
                    if !omitted.isEmpty { changes.append("omit " + quantity(omitted.count)) }
                    if added > 0 { changes.append("add " + quantity(added)) }
                    warnings.append("Returning from this copy alone would " + changes.joined(separator: " and ") + ".")
                    let rim = Set(Patch(expected).boundary)
                    if rim != Set(Patch(actual).boundary) {
                        warnings.append("The return boundary would change. Review the outer rim and holes.")
                    }
                }
                if warnings.isEmpty {
                    notes.append("The return trip preserves every marked piece and both line patterns.")
                }
            }
        }
        let details = warnings + notes
        return Result(tiles: result, note: details.isEmpty ? nil : details.joined(separator: " "),
                      warning: warnings.isEmpty ? nil : warnings.joined(separator: " "), omitted: omitted, shift: move)
    }

    /// Both line layers are checked by Patch independently of cut symbols.
    private static func checkContacts(_ tiles: [Tile], source: Bool) throws {
        let patch = Patch(tiles)
        if !patch.mismatchedEdges.isEmpty || !patch.mismatchedVertices.isEmpty {
            let whereFound = source ? "The source contains" : "The proposed conversion would introduce"
            throw Failure("\(whereFound) incompatible occupied contacts (\(patch.mismatchedEdges.count) edges, \(patch.mismatchedVertices.count) vertices). Conversion cannot preserve this patch.")
        }
        guard tiles.first?.kind.family.isBoyle == true else { return }
        var open = [Edge: BoyleArrow]()
        for tile in tiles {
            for (edge, mark) in zip(tile.edges, tile.boyleArrows) {
                if let other = open.removeValue(forKey: edge.reversed) {
                    if mark.ink != other.ink || mark.tag != -other.tag {
                        throw Failure("Incompatible cut symbols on a shared contact. Conversion stopped.")
                    }
                } else { open[edge] = mark }
            }
        }
    }

    /// Restoring corners or adding complete vertex pieces can cause collisions
    /// between previously disjoint components. Only lattice tests decide them.
    static func checkGeometry(_ tiles: [Tile]) throws {
        var cells = [SIMD2<Int>: [(Tile, CGPoint)]]()
        for tile in tiles {
            try Task.checkCancellation()
            guard tile.origin.coefficients.allSatisfy({ $0.magnitude <= 1 << 48 }) else {
                throw Failure("The coordinates exceed the supported range.")
            }
            let p = tile.center
            let cell = SIMD2(Int(floor(p.x / 3)), Int(floor(p.y / 3)))
            let board = Patch([tile])
            for x in -1...1 {
                for y in -1...1 {
                    guard let near = cells[cell &+ SIMD2(x, y)] else { continue }
                    for (other, q) in near {
                        // As in TilingTransform, a three-unit broad phase
                        // includes the full diameters and projection error.
                        let dx = p.x - q.x, dy = p.y - q.y
                        if dx*dx + dy*dy > 9 { continue }
                        if board.check(other) == .blocked {
                            throw Failure("Conversion would overlap tiles or leave a partial edge contact.")
                        }
                    }
                }
            }
            cells[cell, default: []].append((tile, p))
        }
    }
}
