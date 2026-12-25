import Foundation

/// A finite patch fixes the face geometry more tightly than its markings.
/// Expose ambiguous decorations and incomplete boundary information to callers.
public enum BoyleConversion {
    public struct Result: Sendable {
        public let tiles: [Tile]
        public let note: String?
    }

    fileprivate struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// Defect mode still requires exact, nonoverlapping geometry. Only relax
    /// marking contacts after the exact decoration search has failed.
    public static func convert(_ tiles: [Tile], strict: Bool = true) throws -> Result {
        guard let family = tiles.first?.kind.family,
              tiles.allSatisfy({ $0.kind.family == family }) else {
            throw Failure("Choose a nonempty patch of one family.")
        }
        try checkGeometry(tiles)
        let grid = family == .octagonal || family == .socolar ? AmmannGrid(tiles) : nil
        let faces: [Tile]
        var notes = [String]()
        switch family {
        case .octagonal:
            faces = tiles.map { Tile($0.kind == .octSquare ? .c4Square : .c4Rhomb,
                                     at: $0.origin, turn: $0.turn) }
        case .boyleC4:
            faces = tiles.compactMap { tile in
                guard tile.kind != .c4Octagon else { return nil }
                return Tile(tile.kind == .c4Square ? .octSquare : .octRhomb,
                            at: tile.origin, turn: tile.turn)
            }
            guard !faces.isEmpty else { throw Failure("Add a cut square or rhomb first.") }
        case .socolar, .boyleF4:
            let mapped = try ShieldMap.convert(tiles, grid: grid)
            faces = mapped.tiles
            if let note = mapped.note { notes.append(note) }
        default:
            throw Failure("Choose Ammann–Beenker, Boyle’s C4, Socolar or Boyle’s F4.")
        }
        guard !faces.isEmpty else { throw Failure("No complete face could be recovered.") }
        let result: [Tile]
        if family.isBoyle {
            result = faces
            try checkGeometry(result)
            let hub: Kind = family == .boyleC4 ? .c4Octagon : .f4Dodecagon
            if Set(tiles.filter { $0.kind == hub }.map(\.origin)) != Set(tiles.flatMap(\.parentVertices)) {
                let name = family == .boyleC4 ? "octagons" : "dodecagons"
                notes.append("Missing or isolated \(name) have no counterpart.")
            }
            let source = Patch(tiles)
            if !source.mismatchedEdges.isEmpty || !source.mismatchedVertices.isEmpty {
                notes.append("The unmarked patch cannot record broken red or blue lines.")
            }
            if !Patch(result).mismatchedVertices.isEmpty {
                notes.append("The converted patch contains incompatible vertex stars.")
            }
        } else {
            var seen = Set<Vertex>()
            let hub: Kind = family == .octagonal ? .c4Octagon : .f4Dodecagon
            let vertices = faces.flatMap(\.parentVertices).filter { seen.insert($0).inserted }
            let pieces = faces + vertices.map { Tile(hub, at: $0) }
            try checkGeometry(pieces)
            var solver = Decorations(pieces)
            // Compute a common projection for the new board. Its arrows can
            // differ from manually placed ones. Leave the source intact.
            var fitted = solver
            let guided = grid.map { fitted.useArrows(of: tiles, grid: $0) } ?? false
            let aligned = guided ? try fitted.solve() : nil
            if let aligned {
                result = aligned
                notes.append("This decoration follows a common projection. It can differ from the arrows on your source tiles.")
            } else if let exact = try solver.solve() {
                result = exact
                if guided {
                    notes.append("A local decoration fits, but some projected arrows differ.")
                } else if solver.madeChoice {
                    notes.append("Showing one locally matching decoration. Others may fit.")
                }
            } else if !strict {
                result = solver.allowBreaks()
                let board = Patch(result)
                let e = board.mismatchedEdges.count, v = board.mismatchedVertices.count
                notes.append("Defect mode left \(e) mismatched edge\(e == 1 ? "" : "s") and \(v) broken corner\(v == 1 ? "" : "s"). A better fit may exist.")
            } else {
                throw Failure("No matching red and blue patterns fit these faces. Try Defect mode to inspect the breaks.")
            }
            // A rhomb is encoded by two touching triangles and two tips.
            // Removing it without removing any of its four vertices can
            // leave the F4 geometry unchanged, even inside a hole.
            if family == .socolar, let back = try? ShieldMap.convert(result) {
                let extra = back.tiles.filter { $0.kind == .dodecRhomb }.count
                          - tiles.filter { $0.kind == .dodecRhomb }.count
                if extra > 0 {
                    notes.append("Converting back would add \(extra) rhomb\(extra == 1 ? "" : "s") at gaps with all four vertices present.")
                }
            }
        }
        return Result(tiles: result, note: notes.isEmpty ? nil : notes.joined(separator: " "))
    }

    /// Restoring corners or adding complete vertex pieces can cause collisions
    /// between previously disjoint components. Only lattice tests decide them.
    private static func checkGeometry(_ tiles: [Tile]) throws {
        var cells = [SIMD2<Int>: [(Tile, CGPoint)]]()
        for tile in tiles {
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

/// All markings on a fixed polygon. A symmetry relabels the starting parent
/// corner and cyclically shifts the edge word by the same fraction of a lap.
private struct Decoration {
    let kind: Kind
    let turn, corner: Int
    let mirrored: Bool
    let marks: [BoyleArrow]

    func apply(to piece: Tile) -> Tile {
        let origin = corner == 0 ? piece.origin : piece.parentVertices[corner]
        return Tile(kind, at: origin, turn: piece.turn + turn, mirrored: mirrored)
    }

    static let choices: [Kind: [Decoration]] = {
        var table = [Kind: [Decoration]]()
        for shape in Kind.allCases where shape.family.isBoyle {
            let count: Int
            switch shape {
            case .c4Rhomb: count = 2
            case .c4Square, .f4Square: count = 4
            case .f4Hexagon, .f4TriangleA, .f4TriangleB: count = 3
            default: count = shape.family.order
            }
            let triangle = shape == .f4TriangleA || shape == .f4TriangleB
            for kind in triangle ? [Kind.f4TriangleA, .f4TriangleB] : [shape] {
                for mirrored in kind.canMirror ? [false, true] : [false] {
                    let piece = Tile(kind, mirrored: mirrored)
                    let marks = piece.boyleArrows
                    for i in 0..<count {
                        let shift = i * marks.count / count
                        table[shape, default: []].append(Decoration(
                            kind: kind, turn: i * shape.family.order / count,
                            corner: i * piece.parentVertices.count / count, mirrored: mirrored,
                            marks: Array(marks.suffix(shift) + marks.dropLast(shift))))
                    }
                }
            }
        }
        return table
    }()
}

/// At most 24 poses (the two faces of the dodecagon). Keep all shared chords
/// in the same constraint, so their matches must use the same neighboring pose.
private struct Decorations {
    private struct Arc {
        let neighbor: Int
        let supports: [UInt32]
    }

    private let pieces: [Tile]
    private let choices: [[Decoration]]
    private let graph: [[Arc]]
    private var domains: [UInt32]
    private var trail = [(id: Int, old: UInt32)]()
    private(set) var madeChoice = false

    init(_ pieces: [Tile]) {
        let poses = pieces.map { Decoration.choices[$0.kind]! }
        var graph = [[Arc]](repeating: [], count: pieces.count)
        var open = [Edge: (Int, Int)]()
        for (i, tile) in pieces.enumerated() {
            var contacts = [Int: [(Int, Int)]]()
            for (a, edge) in tile.edges.enumerated() {
                if let (j, b) = open.removeValue(forKey: edge.reversed) {
                    contacts[j, default: []].append((a, b))
                } else {
                    open[edge] = (i, a)
                }
            }
            for j in contacts.keys.sorted() {
                let contact = contacts[j]!
                var forward = [UInt32](repeating: 0, count: poses[i].count)
                var reverse = [UInt32](repeating: 0, count: poses[j].count)
                for (p, x) in poses[i].enumerated() {
                    for (q, y) in poses[j].enumerated() where contact.allSatisfy({ a, b in
                        x.marks[a].tag == -y.marks[b].tag && x.marks[a].ink == y.marks[b].ink
                    }) {
                        forward[p] |= 1 << q
                        reverse[q] |= 1 << p
                    }
                }
                graph[i].append(Arc(neighbor: j, supports: forward))
                graph[j].append(Arc(neighbor: i, supports: reverse))
            }
        }
        self.pieces = pieces
        self.graph = graph
        choices = poses
        domains = poses.map { (1 << $0.count) - 1 }
    }

    /// Prefer a common projection when a finite patch admits several
    /// markings. Leave unfitted components unconstrained. The usual seam
    /// propagation and the two independent line checks still run afterward.
    mutating func useArrows(of source: [Tile], grid: AmmannGrid) -> Bool {
        var keys = [Vertex: Int]()
        for (i, tile) in source.enumerated() {
            let arrows = grid.decorations[i].arrows
            guard !arrows.isEmpty else { continue }
            for (v, a) in zip(tile.vertices, arrows) { keys[v] = a.vertexDirection }
            if tile.kind.family == .octagonal {
                let expected = arrows.map { 2 * $0.edgeSign }
                for (j, pose) in choices[i].enumerated() {
                    if pose.marks.filter({ abs($0.tag) == 2 }).map(\.tag) != expected {
                        domains[i] &= ~(1 << j)
                    }
                }
            }
        }
        guard !keys.isEmpty else { return false }
        if source[0].kind.family == .octagonal {
            for i in source.count..<pieces.count {
                guard let ray = keys[pieces[i].origin] else { continue }
                domains[i] = 1 << modulo(ray/2 - 2, 8)
            }
        } else {
            // The Socolar key points to the sink of a triangle's three
            // long arrows. The similarity turns that ray by +15 degrees.
            for (i, v) in ShieldMap.triangleOrder(source).enumerated() {
                guard let ray = keys[v] else { continue }
                let first = pieces[i].turn + 1
                guard let corner = (0..<3).first(where: { (2*(first + 4*$0) + 23) % 24 == ray }) else {
                    return false
                }
                for (j, pose) in choices[i].enumerated() {
                    if pose.marks[3*corner].tag > 0 || pose.marks[(3*corner+6)%9].tag < 0 {
                        domains[i] &= ~(1 << j)
                    }
                }
            }
        }
        return !domains.contains(0)
    }

    /// Propagate changes until every remaining pose has support on every seam.
    private mutating func propagate(_ seeds: [Int], strict: Bool = true) -> Bool {
        var queue = seeds
        while let i = queue.popLast() {
            for arc in graph[i] {
                let j = arc.neighbor
                var options = domains[i], allowed: UInt32 = 0
                while options != 0 {
                    allowed |= arc.supports[options.trailingZeroBitCount]
                    options &= options - 1
                }
                allowed &= domains[j]
                if allowed == 0 {
                    if strict { return false }
                    continue
                }
                if allowed != domains[j] {
                    if strict { trail.append((j, domains[j])) }
                    domains[j] = allowed
                    queue.append(j)
                }
            }
        }
        return true
    }

    /// Iterative backtracking avoids recursion on large, ragged boundaries.
    /// The edge symbols prune the search. Check the actual two line patterns
    /// independently, including joint fan constraints, before accepting.
    mutating func solve() throws -> [Tile]? {
        var stack = [(id: Int, mark: Int, options: UInt32)]()
        var viable = propagate(Array(pieces.indices))
        var remaining = max(10_000, pieces.count * 12)
        while true {
            if viable {
                var next: Int?
                var width = Int.max
                for i in domains.indices {
                    let n = domains[i].nonzeroBitCount
                    if n > 1 && n < width {
                        next = i
                        width = n
                        if n == 2 { break }
                    }
                }
                if let i = next {
                    madeChoice = true
                    stack.append((i, trail.count, domains[i]))
                } else {
                    let tiles = pieces.indices.map { i in
                        choices[i][domains[i].trailingZeroBitCount].apply(to: pieces[i])
                    }
                    let patch = Patch(tiles)
                    if patch.mismatchedEdges.isEmpty && patch.mismatchedVertices.isEmpty {
                        return tiles
                    }
                }
            }
            guard var branch = stack.popLast() else { return nil }
            guard remaining > 0 else {
                throw BoyleConversion.Failure("The decoration search reached its limit. Try a smaller patch.")
            }
            remaining -= 1
            while trail.count > branch.mark {
                let (i, old) = trail.removeLast()
                domains[i] = old
            }
            let bit: UInt32 = 1 << branch.options.trailingZeroBitCount
            branch.options ^= bit
            if branch.options != 0 { stack.append(branch) }
            trail.append((branch.id, domains[branch.id]))
            domains[branch.id] = bit
            viable = propagate([branch.id])
        }
    }

    /// Keep compatible contacts wherever possible. Propagate from both ends
    /// of the patch, skipping a constraint only when it would empty a domain.
    /// Then change a pose only if this strictly reduces broken adjacencies.
    /// This is a local estimate, not a minimum-defect guarantee.
    mutating func allowBreaks() -> [Tile] {
        var best = [Tile](), score = Int.max
        for order in [Array(pieces.indices), Array(pieces.indices.reversed())] {
            domains = choices.map { (1 << $0.count) - 1 }
            _ = propagate(order, strict: false)
            for i in order where domains[i].nonzeroBitCount > 1 {
                domains[i] = 1 << domains[i].trailingZeroBitCount
                _ = propagate([i], strict: false)
            }
            for _ in 0..<8 {
                var changed = false
                for i in order {
                    func cost(_ p: Int) -> Int {
                        graph[i].reduce(0) { $0 + ($1.supports[p] & domains[$1.neighbor] == 0 ? 1 : 0) }
                    }
                    var lowest = cost(domains[i].trailingZeroBitCount)
                    for p in choices[i].indices where lowest > 0 {
                        let candidate = cost(p)
                        if candidate < lowest {
                            domains[i] = 1 << p
                            lowest = candidate
                            changed = true
                        }
                    }
                }
                if !changed { break }
            }
            let tiles = pieces.indices.map { i in
                choices[i][domains[i].trailingZeroBitCount].apply(to: pieces[i])
            }
            let patch = Patch(tiles)
            let breaks = patch.mismatchedEdges.count + patch.mismatchedVertices.count
            if breaks < score {
                score = breaks
                best = tiles
            }
        }
        return best
    }
}
