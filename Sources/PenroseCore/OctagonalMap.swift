import Foundation

/// Finite correspondence for the registered Ammann–Beenker alphabet.
/// Each square/rhomb determines its long arrows and four vertex claims.
/// Check all cut chords independently, including the hand of the rhomb.
enum OctagonalMap {
    private typealias Failure = BoyleConversion.Failure

    private struct Row {
        let native, cut: Tile
        let hubs: [Tile]
    }

    private static let table: [Row] = {
        var result = [Row]()
        for motif in OctagonalSubstitution.motifs {
            let square = motif.kind == .octSquare
            for turn in 0..<8 {
                let rotated = Tile(motif.kind, turn: turn).carryingMarkings(of: motif)
                let tile = rotated.translated(by: .zero(order: 8) - rotated.matchingPose.origin)
                let marks = AmmannGrid(placed: [tile]).decorations[0].arrows
                let hubs = zip(tile.vertices, marks).map {
                    Tile(.c4Octagon, at: $0, turn: $1.vertexDirection / 2 - 2)
                }
                let signs = Dictionary(uniqueKeysWithValues: zip(tile.vertices, marks.map { 2 * $0.edgeSign }))
                let hubMarks = Dictionary(uniqueKeysWithValues: hubs.flatMap { zip($0.edges, $0.boyleArrows) })
                for (i, v) in tile.vertices.enumerated() where square || i.isMultiple(of: 2) {
                    for mirror in square ? [false] : [false, true] {
                        let candidate = Tile(square ? .c4Square : .c4Rhomb, at: v,
                                             turn: tile.edges[i].direction, mirrored: mirror)
                        let labels = candidate.boyleArrows
                        guard labels.filter({ abs($0.tag) == 2 }).map(\.tag)
                              == candidate.parentVertices.compactMap({ signs[$0] }) else { continue }
                        guard zip(candidate.edges, labels).allSatisfy({ edge, arrow in
                            if abs(arrow.tag) == 2 { return true }
                            guard let other = hubMarks[edge.reversed] else { return false }
                            return arrow.tag == -other.tag && arrow.ink == other.ink
                        }) else { continue }
                        let board = Patch([candidate] + hubs)
                        guard board.mismatchedVertices.isEmpty && board.mismatchedEdges.isEmpty else { continue }
                        result.append(Row(native: tile, cut: candidate, hubs: hubs))
                    }
                }
            }
        }
        return result
    }()

    private static let byNative = Dictionary(grouping: table) { $0.native.matchingPose }
    private static let byCut = Dictionary(grouping: table) { $0.cut }

    static func cut(_ tiles: [Tile]) throws -> [Tile] {
        var result = [Tile](), hubs = [Vertex: Tile]()
        for tile in tiles {
            try Task.checkCancellation()
            let v = tile.matchingPose.origin
            let local = tile.translated(by: .zero(order: 8) - v)
            let rows = (byNative[local.matchingPose] ?? []).filter { AmmannGrid.sameMarkedTile(local, $0.native) }
            guard rows.count == 1, let row = rows.first else {
                throw Failure("The supplied Ammann–Beenker face has no unique C4 encoding for all arrows, keys and A₁ lines.")
            }
            result.append(row.cut.translated(by: v))
            for h in row.hubs {
                let hub = h.translated(by: v)
                if let old = hubs[hub.origin], old != hub {
                    throw Failure("Two supplied vertex keys disagree at a shared C4 octagon.")
                }
                hubs[hub.origin] = hub
            }
        }
        var seen = Set<Vertex>()
        for t in tiles {
            for v in t.vertices where seen.insert(v).inserted {
                if let hub = hubs[v] { result.append(hub) }
            }
        }
        return result
    }

    static func recover(_ tiles: [Tile]) throws -> (tiles: [Tile], warnings: [String]) {
        let hubs = Dictionary(uniqueKeysWithValues: tiles.filter { $0.kind == .c4Octagon }.map { ($0.origin, $0) })
        let faces = tiles.filter { $0.kind != .c4Octagon }
        guard !faces.isEmpty else { throw Failure("Add a cut square or rhomb first.") }
        let sites = Set(faces.flatMap(\.parentVertices))
        let missing = sites.subtracting(hubs.keys)
        var boxes = [[Tile]]()
        for face in faces {
            try Task.checkCancellation()
            let kind: Kind = face.kind == .c4Square ? .octSquare : .octRhomb
            let v = Tile(kind, at: face.origin, turn: face.turn).matchingPose.origin
            let cut = face.translated(by: .zero(order: 8) - v)
            var fits = [Tile]()
            for row in byCut[cut] ?? [] {
                guard row.hubs.allSatisfy({ hub in
                    let expected = hub.translated(by: v)
                    return hubs[expected.origin].map { $0 == expected } ?? true
                }) else { continue }
                let candidate = row.native.translated(by: v)
                let free = candidate.edges.filter { $0.direction % kind.matchingOrientationCount == candidate.matchingPose.turn }
                    .map { Tile(kind, at: $0.a, turn: $0.direction) }
                    .first { AmmannGrid.sameMarkedTile($0, candidate) }
                fits.append(free ?? candidate)
            }
            guard !fits.isEmpty else {
                throw Failure("A C4 face and its supplied octagons have no common Ammann–Beenker encoding. Check the keys and edge signs.")
            }
            boxes.append(fits)
        }
        try BoyleConversion.checkGeometry(boxes.map { $0[0] })
        // Missing octagons are hypothetical variables, never edits to the source.
        // Geometry does not depend on which turn the joint witness uses.
        if !missing.isEmpty {
            try BoyleConversion.checkGeometry(tiles + missing.map { Tile(.c4Octagon, at: $0) })
        }
        var solver = try ConversionDomains(boxes)
        let certified = try solver.consensus { candidate in
            if missing.isEmpty { return true }
            let inferred = try cut(candidate).filter { $0.kind == .c4Octagon && missing.contains($0.origin) }
            let patch = Patch(tiles + inferred)
            return patch.mismatchedEdges.isEmpty && patch.mismatchedVertices.isEmpty
        }
        let output = certified.compactMap { $0 }
        var warnings = [String]()
        if !missing.isEmpty {
            let count = missing.count == 1 ? "octagon at one site" : "octagons at \(missing.count) sites"
            warnings.append("Missing C4 \(count). Only markings common to every supported assignment are shown.")
        }
        if !Set(hubs.keys).isSubset(of: sites) {
            warnings.append("Isolated octagons have no corresponding face.")
        }
        if output.count != faces.count {
            let count = faces.count - output.count
            let label = count == 1 ? "face" : "faces"
            warnings.append("Withheld \(count) \(label) with multiple compatible markings.")
        }
        guard !output.isEmpty else { throw Failure(warnings.joined(separator: " ")) }
        return (output, warnings)
    }
}
