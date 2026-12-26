import Foundation

/// Joint finite constraints on the poses of fixed footprints. Arc consistency
/// prunes the domains. A result needs a whole-patch witness, then every emitted
/// pose must survive an explicit search for a different joint witness.
struct ConversionDomains {
    private struct Arc {
        let neighbor: Int
        let supports: [UInt32]
    }

    private let choices: [[Tile]]
    private let graph: [[Arc]]
    private var domains: [UInt32]
    private var trail = [(id: Int, old: UInt32)]()
    private var budget: Int

    init(_ choices: [[Tile]]) throws {
        guard !choices.isEmpty, choices.allSatisfy({ (1...24).contains($0.count) }) else {
            throw BoyleConversion.Failure("A required face has no compatible marking in the supported alphabet.")
        }
        var graph = [[Arc]](repeating: [], count: choices.count)
        func link(_ i: Int, _ j: Int, _ accepts: (Int, Int) -> Bool) {
            var forward = [UInt32](repeating: 0, count: choices[i].count)
            var reverse = [UInt32](repeating: 0, count: choices[j].count)
            for p in choices[i].indices {
                for q in choices[j].indices where accepts(p, q) {
                    forward[p] |= 1 << q
                    reverse[q] |= 1 << p
                }
            }
            graph[i].append(Arc(neighbor: j, supports: forward))
            graph[j].append(Arc(neighbor: i, supports: reverse))
        }
        if choices[0][0].kind.family.isBoyle {
            // Pose changes can rotate the starting corner. Label each physical
            // edge before matching, including every chord at a shared cut.
            var labels = [[[BoyleArrow]]]()
            var open = [Edge: (piece: Int, side: Int)]()
            for (i, box) in choices.enumerated() {
                try Task.checkCancellation()
                let edges = box[0].edges
                let rows = try box.map { tile -> [BoyleArrow] in
                    let ring = tile.edges, marks = tile.boyleArrows
                    guard let start = ring.firstIndex(of: edges[0]), marks.count == edges.count,
                          ring.count == edges.count, edges.indices.allSatisfy({
                              edges[$0] == ring[(start + $0) % ring.count]
                          }) else {
                        throw BoyleConversion.Failure("The candidate F4 markings do not share one footprint.")
                    }
                    return start == 0 ? marks : Array(marks[start...] + marks[..<start])
                }
                labels.append(rows)
                var contacts = [Int: [(Int, Int)]]()
                for (side, edge) in edges.enumerated() {
                    if let other = open.removeValue(forKey: edge.reversed) {
                        contacts[other.piece, default: []].append((side, other.side))
                    } else {
                        open[edge] = (i, side)
                    }
                }
                for (j, shared) in contacts {
                    link(i, j) { p, q in
                        shared.allSatisfy { a, b in
                            let x = labels[i][p][a], y = labels[j][q][b]
                            return x.ink == y.ink && x.tag == -y.tag
                        }
                    }
                }
            }
        } else {
            // C4 missing hubs are common variables, including point contacts.
            let keys = choices.map { box in
                box.map { tile in
                    let arrows = AmmannGrid(placed: [tile]).decorations[0].arrows
                    return Dictionary(uniqueKeysWithValues: zip(tile.vertices, arrows.map(\.vertexDirection)))
                }
            }
            var incident = [Vertex: [Int]]()
            for (i, box) in choices.enumerated() {
                try Task.checkCancellation()
                for v in box[0].vertices {
                    for j in incident[v] ?? [] {
                        link(i, j) { p, q in keys[i][p][v] == keys[j][q][v] }
                    }
                    incident[v, default: []].append(i)
                }
            }
        }
        self.choices = choices
        self.graph = graph
        domains = choices.map { (1 << $0.count) - 1 }
        budget = max(20_000, choices.count * 50)
    }

    private mutating func propagate(_ seeds: [Int]) -> Bool {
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
                if allowed == 0 { return false }
                if allowed != domains[j] {
                    trail.append((j, domains[j]))
                    domains[j] = allowed
                    queue.append(j)
                }
            }
        }
        return true
    }

    private mutating func rollback(to mark: Int) {
        while trail.count > mark {
            let (i, old) = trail.removeLast()
            domains[i] = old
        }
    }

    /// Iterative search. At a leaf, check the two line layers and entire
    /// vertex fans independently of the pairwise discrete symbol constraints.
    private mutating func witness(_ order: [Int], excluding index: Int? = nil,
                                  bit: UInt32 = 0, check: ([Tile]) throws -> Bool) throws -> [UInt32]? {
        let initial = trail.count
        defer { rollback(to: initial) }
        if let index {
            trail.append((index, domains[index]))
            domains[index] &= ~bit
            if domains[index] == 0 || !propagate([index]) { return nil }
        }
        var stack = [(id: Int, mark: Int, options: UInt32)]()
        var viable = true
        while true {
            try Task.checkCancellation()
            if viable {
                var next: Int?
                var width = Int.max
                for i in order {
                    let n = domains[i].nonzeroBitCount
                    if n > 1 && n < width {
                        next = i
                        width = n
                        if n == 2 { break }
                    }
                }
                if let i = next {
                    stack.append((i, trail.count, domains[i]))
                } else {
                    let tiles = choices.indices.map { choices[$0][domains[$0].trailingZeroBitCount] }
                    let patch = Patch(tiles)
                    if patch.mismatchedEdges.isEmpty && patch.mismatchedVertices.isEmpty,
                       try check(tiles) { return domains }
                }
            }
            guard var branch = stack.popLast() else { return nil }
            guard budget > 0 else {
                throw BoyleConversion.Failure("The joint decoration search reached its limit. Uniqueness is unresolved. Try a smaller patch.")
            }
            budget -= 1
            rollback(to: branch.mark)
            let choice: UInt32 = 1 << branch.options.trailingZeroBitCount
            branch.options ^= choice
            if branch.options != 0 { stack.append(branch) }
            trail.append((branch.id, domains[branch.id]))
            domains[branch.id] = choice
            viable = propagate([branch.id])
        }
    }

    /// A single-site change to a verified Boyle witness is another joint
    /// witness if its shared symbols and all incident line fans still fit.
    /// This avoids replaying a large board for each exposed hub. Failure
    /// here proves nothing and still requires the full exclusion search.
    private func singleSiteChoices(_ order: [Int], _ first: [UInt32]) throws -> Set<Int> {
        guard !order.isEmpty else { return [] }
        var ambiguous = Set<Int>()
        let tiles = choices.indices.map { choices[$0][first[$0].trailingZeroBitCount] }
        var incident = [Vertex: [Int]]()
        for i in tiles.indices {
            for v in tiles[i].vertices { incident[v, default: []].append(i) }
        }
        for i in order {
            try Task.checkCancellation()
            let neighbors = Set(tiles[i].vertices.flatMap { incident[$0] ?? [] }).subtracting([i])
            let surrounding = Patch(neighbors.map { tiles[$0] })
            var alternatives = domains[i] & ~first[i]
            while alternatives != 0 {
                let p = alternatives.trailingZeroBitCount
                alternatives &= alternatives - 1
                guard graph[i].allSatisfy({ $0.supports[p] & first[$0.neighbor] != 0 }) else { continue }
                if surrounding.check(choices[i][p]) == .legal {
                    ambiguous.insert(i)
                    break
                }
            }
        }
        return ambiguous
    }

    mutating func consensus(check extra: (([Tile]) throws -> Bool)? = nil) throws -> [Tile?] {
        let check = extra ?? { _ in true }
        let conflict = BoyleConversion.Failure("No joint marking preserves the supplied keys, arrows and both line patterns on these footprints.")
        guard propagate(Array(choices.indices)) else { throw conflict }
        let order = domains.indices.filter { domains[$0].nonzeroBitCount > 1 }
        guard let first = try witness(order, check: check) else { throw conflict }
        let local = extra == nil && choices[0][0].kind.family.isBoyle
        var ambiguous = local ? try singleSiteChoices(order, first) : []
        for i in order where !ambiguous.contains(i) {
            if let other = try witness(order, excluding: i, bit: first[i], check: check) {
                for j in order where first[j] != other[j] { ambiguous.insert(j) }
            }
        }
        return choices.indices.map { ambiguous.contains($0) ? nil : choices[$0][first[$0].trailingZeroBitCount] }
    }
}
