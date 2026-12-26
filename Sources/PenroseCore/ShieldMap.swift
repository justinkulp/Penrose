import Foundation

/// The Socolar to F4 similarity is α = (1+ζ)/√3, ζ = exp(iπ/6).
/// Work on the parent lattice. Triangle centroids and their spokes are
/// exact in tripled coordinates. All islands must share one translation.
enum ShieldMap {
    private typealias Failure = BoyleConversion.Failure
    private static let zero = Vertex.zero(order: 12)
    private static func e(_ k: Int) -> Vertex { .unit(k, order: 12) }

    private static func triple(_ v: Vertex, _ d: Int) -> Vertex {
        let shifted = v + v.rotated(by: 1)
        return shifted.rotated(by: 1) + shifted.rotated(by: -1) + e(d-1) + e(d+1)
    }

    /// Reduce the common lattice remainder modulo 3. Multiplication by
    /// (2−√3)^6 preserves its class and keeps the offset below 0.001 units.
    private static func correction(_ v: Vertex) -> Vertex {
        let m = v.coefficients.map { modulo($0 + 1, 3) - 1 }
        var remainder = Vertex(m[0], m[1], m[2], m[3], order: 12)
        for _ in 0..<6 {
            remainder = remainder + remainder - remainder.rotated(by: 1) - remainder.rotated(by: -1)
        }
        return remainder
    }

    /// β = 1/α = 1+ζ−2ζ²+ζ³. Also β/√3 = ζ²−ζ³.
    private static func center(_ p: Vertex, _ k: Int) -> Vertex {
        let q = p.rotated(by: 2)
        return p + p.rotated(by: 1) - q - q + p.rotated(by: 3) + e(k+2) - e(k+3)
    }

    static func triangleCenter(_ tile: Tile) -> Vertex {
        center(tile.origin, tile.turn + 7)
    }

    static func parentFace(_ tile: Tile) -> Tile {
        let square = tile.kind == .f4Square
        return Tile(square ? .dodecSquare : .hexagon,
                    at: center(tile.origin, tile.turn - 1),
                    turn: tile.turn + (square ? 1 : 0))
    }

    /// Physical order starts at the triangle opposite the first black side.
    /// Printed Socolar signs point opposite to the app's OriginalArrow convention.
    private static func read(_ tile: Tile) -> (signs: [Int], sectors: [String]) {
        let marks = tile.boyleArrows
        let signs = marks.filter { $0.ink == .cyan && $0.tag != 0 }.map { -$0.tag }
        let sectors = marks.filter { $0.ink == .black }.map {
            if tile.kind == .f4Square { return $0.tag > 0 ? "0+0" : "0-0" }
            return $0.tag > 0 ? "0+0+" : "-0-0"
        }
        return (signs, sectors)
    }

    /// A cut polygon or supported triangle pair also contributes a record
    /// when some of its corner triangles are missing. Keep those partial
    /// records for verifying the inverse, without inventing the missing keys.
    private struct Record {
        let footprint: Tile
        let signs: [Int]
        let sectors: [String]
    }

    static func recover(_ tiles: [Tile]) throws -> (tiles: [Tile], warnings: [String], notes: [String]) {
        var records = [Record]()
        var keys = [Vertex: Int](), sides = [Edge: Tile]()
        var faces = [Tile](), unsupported = 0, partialPairs = 0
        for t in tiles where t.kind == .f4TriangleA || t.kind == .f4TriangleB {
            guard let k = ConversionArrows.triangleKey(t.boyleArrows, turn: t.turn),
                  keys.updateValue(k.rotation, forKey: triangleCenter(t)) == nil else {
                throw Failure("The F4 triangles do not define distinct ordered keys.")
            }
        }
        func emit(_ footprint: Tile, _ signs: [Int], _ sectors: [String]) throws {
            records.append(Record(footprint: footprint, signs: signs, sectors: sectors))
            let claims = footprint.vertices.compactMap { keys[$0] }
            guard claims.count == footprint.vertices.count else {
                unsupported += 1
                return
            }
            guard let t = Tile.socolarFace(on: footprint, signs: signs, keys: claims, sectors: sectors) else {
                throw Failure("A supported face cannot be encoded with its supplied Socolar sectors, triangle keys and signs.")
            }
            faces.append(t)
        }
        for tile in tiles {
            try Task.checkCancellation()
            switch tile.kind {
            case .f4Square, .f4Hexagon:
                let data = read(tile)
                try emit(parentFace(tile), data.signs, data.sectors)
            case .f4TriangleA, .f4TriangleB:
                let points = tile.parentVertices
                for i in 0..<3 {
                    let side = Edge(a: points[i], b: points[(i+1)%3], tag: 0, direction: (tile.turn+6+4*i)%12)
                    if let neighbor = sides[side.reversed] {
                        // A shared black arrow alone is insufficient. Both
                        // triangles must meet on side zero in opposite hands.
                        guard i == 0, side.b == neighbor.origin, tile.kind != neighbor.kind,
                              tile.mirrored != neighbor.mirrored else {
                            partialPairs += 1
                            continue
                        }
                        // CCW from the western acute corner, then the lower
                        // triangle center, eastern tip and upper center.
                        let face = Tile(.dodecRhomb, at: center(side.a, side.direction+6), turn: side.direction-1)
                        let sectors = [neighbor, tile].flatMap { t in
                            [t.kind == .f4TriangleB ? "+" : "-", t.boyleArrows[0].tag > 0 ? "-0-0+" : "-0+0+"]
                        }
                        try emit(face, [-1,1,-1,1], sectors)
                    }
                    sides[side] = tile
                }
            default: break
            }
        }
        var warnings = [String]()
        if unsupported > 0 {
            let label = unsupported == 1 ? "face" : "faces"
            warnings.append("Withheld \(unsupported) \(label) with missing corner triangles.")
        }
        if partialPairs > 0 {
            let label = partialPairs == 1 ? "pair" : "pairs"
            warnings.append("Withheld \(partialPairs) triangle \(label) without a supported rhomb marking.")
        }
        let hubs = Set(tiles.filter { $0.kind == .f4Dodecagon }.map(\.origin))
        if hubs != Set(tiles.flatMap(\.parentVertices)) {
            warnings.append("Missing or isolated dodecagons change the support of the inverse.")
        }
        if !Set(keys.keys).isSubset(of: Set(faces.flatMap(\.vertices))) {
            warnings.append("Some triangle keys have no fully supported face.")
        }
        guard !faces.isEmpty else {
            throw Failure((warnings + ["No fully supported Socolar face remains."]).joined(separator: " "))
        }
        // Independent occupied-support return. Withhold the original poses,
        // hands and ink. Restore only occupied sites from the printed records.
        let retained = try solve(records, keys: keys, hubs: hubs)
        let original = Set(tiles)
        guard retained.shift == zero, Set(retained.tiles).isSubset(of: original) else {
            throw Failure("The inverse with the original occupation disagrees with a placed F4 marking.")
        }
        warnings += retained.warnings
        let count = retained.tiles.count
        let notes = ["The printed sectors, keys and original occupied sites recover \(count) of \(tiles.count) F4 pieces."]
        return (faces, warnings, notes)
    }

    /// Each printed sector fixes the spoke class used to construct the
    /// triangle at its vertex. Adjacent faces, including point contacts,
    /// must agree on the class, complete key and any required triangle ink.
    static func shield(_ source: [Tile]) throws -> (tiles: [Tile], shift: Vertex, warnings: [String]) {
        var records = [Record](), keys = [Vertex: Int]()
        for tile in source {
            try Task.checkCancellation()
            let marks = AmmannGrid(placed: [tile]).decorations[0].arrows
            guard let sectors = tile.socolarSectors, sectors.count == tile.edges.count,
                  marks.count == sectors.count else {
                throw Failure("This face lacks a fully determined Socolar marking.")
            }
            for (v, mark) in zip(tile.vertices, marks) {
                guard let key = mark.socolarKey else { throw Failure("A Socolar key is unresolved.") }
                if let previous = keys.updateValue(key, forKey: v), previous != key {
                    throw Failure("The supplied Socolar keys disagree at a shared vertex.")
                }
            }
            records.append(Record(footprint: tile, signs: marks.map { -$0.edgeSign }, sectors: sectors))
        }
        return try solve(records, keys: keys, hubs: nil)
    }

    private static func solve(_ records: [Record], keys: [Vertex: Int], hubs: Set<Vertex>?) throws
        -> (tiles: [Tile], shift: Vertex, warnings: [String]) {
        var spokes = [Vertex: Int](), ink = [Vertex: Kind]()
        var vertices = [Vertex](), polygons = [[Tile]]()
        var correctionVector: Vertex?
        func corner(_ v: Vertex, _ d: Int) throws -> Vertex {
            let t = triple(v, d)
            if correctionVector == nil { correctionVector = correction(t) }
            let q = (t - (correctionVector ?? zero)).coefficients
            guard q.allSatisfy({ $0.isMultiple(of: 3) }) else {
                throw Failure("One F4 lattice translation cannot preserve the relative positions of all components.")
            }
            return Vertex(q[0]/3, q[1]/3, q[2]/3, q[3]/3, order: 12)
        }
        for record in records {
            try Task.checkCancellation()
            let t = record.footprint, edges = t.edges, sectors = record.sectors
            var cuts = [Vertex]()
            for (i, e) in edges.enumerated() {
                let v = e.a
                let s = e.direction + (sectors[i].first == "0" ? 0 : 1)
                let d = s % 4
                if let previous = spokes.updateValue(d, forKey: v) {
                    guard previous == d else {
                        throw Failure("The supplied Socolar spoke classes disagree at a shared vertex.")
                    }
                } else if keys[v] != nil {
                    vertices.append(v)
                }
                if let k = keys[v], !SocolarGlyph.compatible(sectors[i], direction: e.direction).contains(k) {
                    throw Failure("A supplied triangle key disagrees with an occupied Socolar sector.")
                }
                if sectors[i].count == 5 {
                    let prior = sectors[(i + sectors.count - 1) % sectors.count]
                    let kind: Kind = prior == "+" ? .f4TriangleB : .f4TriangleA
                    if let old = ink.updateValue(kind, forKey: v), old != kind {
                        throw Failure("The supplied rhomb sectors require conflicting F4 triangle types.")
                    }
                }
                cuts.append(try corner(v, s))
            }
            if t.kind == .dodecRhomb { continue }
            // Each black side of the central polygon reads the printed
            // sector. Its following directed cyan chord reads the edge sign.
            let kind: Kind = t.kind == .hexagon ? .f4Hexagon : .f4Square
            var options = [Tile]()
            for i in cuts.indices {
                let start = cuts[(i+cuts.count-1)%cuts.count]
                guard let turn = (0..<12).first(where: { e($0) == cuts[i] - start }) else {
                    throw Failure("The supplied Socolar sectors do not form a closed F4 face.")
                }
                for mirror in [false, true] {
                    let candidate = Tile(kind, at: start, turn: turn, mirrored: mirror)
                    let ends = candidate.parentVertices
                    let data = read(candidate)
                    if cuts.indices.allSatisfy({ j in
                        let q = (i+j)%cuts.count
                        return ends[(j+1)%cuts.count] == cuts[q] && data.signs[j] == record.signs[q]
                            && data.sectors[j] == sectors[q]
                    }) { options.append(candidate) }
                }
            }
            guard !options.isEmpty else {
                throw Failure("No F4 face matches all supplied edge signs and key sectors.")
            }
            polygons.append(options)
        }
        var boxes = [[Tile]]()
        for v in vertices {
            guard let spoke = spokes[v] else { throw Failure("Missing F4 spoke.") }
            var options = [Tile]()
            for ray in stride(from: spoke, to: 12, by: 4) {
                let start = try corner(v, ray)
                for kind in [Kind.f4TriangleA, .f4TriangleB] where ink[v] == nil || ink[v] == kind {
                    for mirror in [false, true] {
                        let t = Tile(kind, at: start, turn: ray-1, mirrored: mirror)
                        if ConversionArrows.triangleKey(t.boyleArrows, turn: t.turn)?.rotation == keys[v] {
                            options.append(t)
                        }
                    }
                }
            }
            guard !options.isEmpty else { throw Failure("No F4 triangle preserves the supplied key and spoke.") }
            boxes.append(options)
        }
        guard let first = boxes.first?.first, let corner = vertices.first else {
            throw Failure("No corner triangles are supported by the supplied marks.")
        }
        let shift = triangleCenter(first) - corner
        boxes += polygons
        var seen = Set<Vertex>()
        for piece in boxes.map({ $0[0] }) {
            for v in piece.parentVertices where seen.insert(v).inserted {
                if let hubs, !hubs.contains(v) { continue }
                boxes.append([false, true].flatMap { mirror in
                    (0..<12).map { Tile(.f4Dodecagon, at: v, turn: $0, mirrored: mirror) }
                })
            }
        }
        try BoyleConversion.checkGeometry(boxes.map { $0[0] })
        var solver = try ConversionDomains(boxes)
        let consensus = try solver.consensus()
        let result = consensus.compactMap { $0 }
        guard !result.isEmpty else { throw Failure("Every F4 piece has more than one supported marking.") }
        let count = boxes.count - result.count
        let warnings = count == 0 ? [] : ["Withheld \(count) F4 pieces with multiple compatible markings."]
        return (result, shift, warnings)
    }
}
