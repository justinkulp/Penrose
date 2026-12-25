import Foundation

/// Ammann, Grünbaum & Shephard, §4, Fig. 15, with whole rim squares as
/// in Socolar (1989), Figs. 1(b), 5(a). Socolar calls this deflation
/// before rescaling. From a canonical first edge k, his square arrow
/// points to k+5. His bent rhomb arrow ends at k+1 if the first key wedge
/// goes from long to short (0031), at k otherwise (4061).
/// Full keys and edge signs follow Gähler, §3, Figs. 1–2. The refined
/// A1 bars are Boyle & Steinhardt's, Figs. 11–12.
enum OctagonalSubstitution {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    // A code gives the four vertex keys in CCW order, in units of π/4
    // relative to the first edge. Start the square at its arrow source
    // (++−−). Start the rhomb (+−+−) at the acute tip for which the next
    // key is 0. Thus 0031 and 4061 use the same bars but distinct keys.
    private struct Rule {
        let registration: A1Registration
        let inside, rim: [Int]

        init(_ x: Int, _ y: Int, _ inside: [Int], _ rim: [Int]) {
            // A fixed interior representative encodes this motif in the
            // existing board format. It is never used to choose children.
            registration = A1Registration(x: CGFloat(x)/16, y: CGFloat(y)/16,
                                          m: 1, n: 1, turn: 0, tieTurn: 0)
            self.inside = inside
            self.rim = rim
        }

        func tile(_ kind: Kind, at vertex: Vertex, turn: Int) -> Tile {
            var face = Tile(kind, at: vertex, turn: turn)
            face.a1 = registration
            return face
        }
    }

    // Derivation of the finite alphabet. Intersect the four translated
    // octagons for a face, then split at bond bisectors and key sectors.
    // This gives 16 rhomb and 32 square cells, eight each modulo rotations.
    // For a child offset t the image (1−√2)w + t* of a whole parent cell
    // lies in one child cell. Read its keys there, reversing each inherited
    // key (+4), including the limiting choice at a singular vertex.
    // Columns are interior faces in the order below, then squares on AB,
    // BC, CD, DA. Only the code selects a row, never a fitted shift.
    private static let rhombs = [
        0031: Rule( 2,  0, [4061, 3031, 7061], [1357, 4057, 6052, 1052]),
        1061: Rule(-1,  1, [5031, 6061, 2031], [1052, 4052, 6352, 1357]),
        2031: Rule( 0, -4, [6061, 3031, 7061], [1352, 4057, 6052, 1052]),
        3031: Rule( 2,  2, [7061, 3031, 7061], [1357, 4057, 6052, 1352]),
        4061: Rule(-3,  0, [0031, 6061, 2031], [1052, 4052, 6352, 1357]),
        5031: Rule( 2, -2, [1061, 3031, 7061], [1357, 4057, 6052, 1052]),
        6061: Rule( 0,  3, [2031, 6061, 2031], [1057, 4052, 6352, 1357]),
        7061: Rule(-3, -3, [3031, 6061, 2031], [1052, 4052, 6352, 1057])
    ]

    private static let squares = [
        1052: Rule(-4,  3, [5031, 4061, 2031, 7061, 1357], [1052, 4057, 6352, 1052]),
        1057: Rule(-6,  3, [5031, 4061, 2031, 4061, 1357], [1052, 4057, 6052, 6052]),
        1352: Rule(-3,  6, [5031, 4061, 5031, 7061, 1357], [4052, 4052, 6352, 1052]),
        1357: Rule(-6,  6, [5031, 4061, 5031, 4061, 1357], [4052, 4052, 6052, 6052]),
        4052: Rule(-5,  1, [0031, 7061, 2031, 7061, 1357], [1052, 4057, 6352, 1352]),
        4057: Rule(-7,  2, [0031, 7061, 2031, 4061, 1357], [1052, 4057, 6052, 6352]),
        6052: Rule(-1,  5, [2031, 1061, 2031, 7061, 1357], [1057, 4057, 6352, 1052]),
        6352: Rule(-2,  7, [2031, 1061, 5031, 7061, 1357], [4057, 4052, 6352, 1052])
    ]


    private static func read(_ parent: Tile) throws -> (Rule, Int) {
        let invalid = Failure("This tile’s arrows or A1 lines do not give an Ammann–Beenker motif. Check its markings before inflating.")
        guard parent.kind.family == .octagonal else { throw invalid }
        let local = Tile(parent.kind, turn: parent.turn).carryingMarkings(of: parent)
        let marks = AmmannGrid(placed: [local]).decorations[0]
        let arrows = marks.arrows
        guard arrows.count == 4 else { throw invalid }
        let square = parent.kind == .octSquare
        let signs = square ? [1,1,-1,-1] : [1,-1,1,-1]
        var matched: (Rule, Int)?
        for start in stride(from: 0, to: 4, by: square ? 1 : 2) {
            let turn = parent.turn + 2*start
            var code = 0
            for i in 0..<4 {
                let arrow = arrows[(start+i) % 4]
                guard arrow.edgeSign == signs[i] else { code = -1; break }
                code = 10*code + modulo(arrow.vertexDirection/2 - turn, 8)
            }
            guard let rule = (square ? squares : rhombs)[code] else { continue }
            let reference = rule.tile(parent.kind, at: local.vertices[start], turn: turn)
            let bars = AmmannGrid(placed: [reference]).decorations[0].segments
            guard AmmannGrid.sameBars(marks.segments, bars) else { continue }
            guard matched == nil else {
                throw Failure("More than one Ammann–Beenker substitution fits this tile’s markings. Inflation stopped without choosing one.")
            }
            matched = (rule, start)
        }
        guard let matched else { throw invalid }
        return matched
    }

    static let motifs = rhombs.values.map { $0.tile(.octRhomb, at: .zero(order: 8), turn: 0) }
        + squares.values.map { $0.tile(.octSquare, at: .zero(order: 8), turn: 0) }

    static func inflate(_ tiles: [Tile]) throws -> [Tile] {
        var seen = [Tile: Tile]()
        var children = [Tile]()
        func emit(_ kind: Kind, _ code: Int, at v: Vertex, turn: Int) throws {
            let rule = (kind == .octSquare ? squares : rhombs)[code]!
            let child = rule.tile(kind, at: v, turn: turn)
            let footprint = child.matchingPose
            if let other = seen[footprint] {
                guard other == child else {
                    throw Failure("Two parents give different marks to one child. Check the shared arrows and A1 lines before inflating.")
                }
            } else {
                seen[footprint] = child
                children.append(child)
            }
        }

        // Multiplication by 1 + ζ + ζ⁻¹ = 1 + √2 in the integral basis.
        func scaled(_ v: Vertex) -> Vertex { v + v.rotated(by: 1) + v.rotated(by: -1) }
        for parent in tiles {
            try Task.checkCancellation()
            let (rule, start) = try read(parent)
            let k = parent.turn + 2*start
            let edges = parent.edges
            let corners = (0..<4).map { scaled(edges[(start+$0) % 4].a) }
            let a = corners[0], b = corners[1], c = corners[2], d = corners[3]
            let inner = rule.inside
            try emit(.octRhomb, inner[0], at: a, turn: k)
            if parent.kind == .octRhomb {
                try emit(.octRhomb, inner[1], at: c, turn: k+4)
                // The central rhomb runs from B to D. Its marks select
                // which acute corner starts the canonical motif.
                let fromB = inner[2] == 2031
                try emit(.octRhomb, inner[2], at: fromB ? b : d, turn: k + (fromB ? 2 : 6))
            } else {
                try emit(.octRhomb, inner[1], at: a, turn: k+1)
                try emit(.octRhomb, inner[2], at: b, turn: k+2)
                try emit(.octRhomb, inner[3], at: d, turn: k+7)
                let centerTip = a + scaled(.unit(k+1, order: 8))
                try emit(.octSquare, inner[4], at: centerTip, turn: k+4)
            }

            // Follow each parent arrow for one unit, then along a square
            // diagonal of length √2. Neighbors supply the same whole square.
            for i in 0..<4 {
                let edge = edges[(start+i) % 4]
                let forward = parent.kind == .octSquare ? i < 2 : i.isMultiple(of: 2)
                let head = corners[forward ? (i+1) % 4 : i]
                let direction = forward ? edge.direction : edge.reversed.direction
                try emit(.octSquare, rule.rim[i], at: head, turn: direction+3)
            }
        }
        return children
    }
}
