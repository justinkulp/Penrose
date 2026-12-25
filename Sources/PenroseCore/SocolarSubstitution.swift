import Foundation

/// Socolar, Phys. Rev. B 39, 10519 (1989), Figs. 1(c) and 5(b,c).
/// Substitute a directed tile locally. The two layouts per shape are
/// mirror images. The finite refinements carry complete vertex keys,
/// including the part outside each drawn corner, through repeated steps.
enum SocolarSubstitution {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    // Offset from the enlarged initial vertex in 1, ζ, ζ², ζ³ and the
    // child's first edge direction. All coordinates are relative to the
    // parent's first edge. Hex digits encode key rotations in CCW order.
    private typealias Position = (Int, Int, Int, Int, Int)

    private struct Rule {
        let kind: Kind
        let registration: A1Registration
        let positions: [Position]
        let codes: [Int]

        init(_ kind: Kind, _ x: Int, _ y: Int, _ n: Int, _ positions: [Position], _ codes: [Int]) {
            precondition(positions.count == codes.count)
            self.kind = kind
            // One interior representative per discrete marking for the
            // existing board format. Never used to select the next layout.
            registration = A1Registration(x: CGFloat(x)/64, y: CGFloat(y)/64,
                                          m: 1, n: n, turn: 0, tieTurn: 0)
            self.positions = positions
            self.codes = codes
        }

        func tile(at vertex: Vertex, turn: Int) -> Tile {
            var tile = Tile(kind, at: vertex, turn: turn)
            tile.a1 = registration
            return tile
        }
    }

    // Split each admissible face window at the edge bisectors and all
    // three pairwise comparisons of the dual tips at each vertex. Reduce
    // by rotation, retaining 5 square, 3 rhomb and 5 hexagon states per
    // hand. Read child keys in the cells reached by (2−√3)w + offset*.
    // Retain the whole hexagons shown in Fig. 1(c), including shared ones.
    // Exterior-centered squares belong to neighboring substitutions.
    private static let hexA: [Position] = [
        (-3,-1,3,3,10), (-2,-1,2,2,0), (-2,-1,2,2,11), (-2,0,4,3,7),
        (-1,-1,2,3,1), (-1,0,2,1,1), (-1,1,3,2,0), (-1,1,3,2,4),
        (-1,1,3,2,5), (-1,1,3,2,8), (-1,1,3,2,9), (0,0,0,0,11),
        (0,0,1,1,1), (0,0,1,1,4), (0,0,1,1,8), (0,0,1,1,9),
        (0,1,1,1,0), (0,1,1,1,11), (0,1,3,2,10), (0,2,3,2,10),
        (0,2,4,2,7), (0,2,4,2,8), (1,1,-1,-1,0), (1,1,2,1,3),
        (1,2,1,-1,6), (1,2,1,0,2), (1,2,1,0,6), (1,2,1,0,10),
        (1,2,2,0,0), (1,2,2,0,1), (2,2,0,-1,3), (2,2,0,-1,4),
        (2,3,2,0,3), (2,3,3,1,4)
    ]
    private static let hexB: [Position] = [
        (-2,-1,2,2,9), (-2,0,4,3,9), (-2,0,4,3,10), (-2,1,5,3,8),
        (-1,-1,0,1,0), (-1,0,2,2,2), (-1,0,2,2,6), (-1,0,2,2,7),
        (-1,0,2,2,10), (-1,0,2,2,11), (-1,0,3,2,11), (-1,1,3,3,11),
        (0,-1,1,1,3), (0,0,0,0,1), (0,0,0,0,2), (0,1,1,0,0),
        (0,1,1,0,3), (0,1,1,0,8), (0,1,1,1,0), (0,2,3,1,2),
        (0,2,3,1,3), (0,2,3,1,6), (0,2,4,2,5), (1,1,1,0,10),
        (1,1,1,0,11), (1,1,1,1,1), (1,2,2,1,0), (1,2,2,1,4),
        (1,2,2,1,8), (1,3,2,0,8), (2,2,0,-1,1), (2,3,2,0,5),
        (2,3,2,0,6), (3,3,0,-1,2)
    ]
    private static let rhombA: [Position] = [
        (0,0,0,0,11), (0,0,1,1,9), (0,1,1,-1,0), (1,1,-1,-1,0),
        (1,2,1,0,6), (1,2,1,0,10), (2,2,0,-1,0), (2,2,0,-1,3),
        (2,2,0,-1,4), (2,2,0,0,0), (2,3,2,0,6), (3,4,0,-2,3),
        (3,4,1,-1,5)
    ]
    private static let rhombB: [Position] = [
        (0,0,0,0,11), (0,0,1,1,9), (0,1,1,-1,0), (1,1,-1,-1,0),
        (1,2,1,0,6), (1,2,1,0,9), (1,2,1,0,10), (2,2,0,-1,0),
        (2,2,0,-1,4), (2,2,0,0,0), (2,3,2,0,6), (3,4,0,-2,3),
        (3,4,1,-1,5)
    ]
    private static let squareA: [Position] = [
        (-1,0,2,2,10), (0,1,1,0,0), (0,1,1,0,3), (0,1,1,0,7),
        (0,1,1,0,8), (0,1,1,1,0), (1,1,1,0,10), (1,1,1,0,11),
        (1,2,2,1,7)
    ]
    private static let squareB: [Position] = [
        (-1,0,2,2,10), (0,0,0,0,1), (0,1,1,0,0), (0,1,1,0,3),
        (0,1,1,0,8), (0,1,1,1,0), (1,1,1,0,10), (1,1,1,0,11),
        (1,1,1,1,1)
    ]

    private static let rules: [Int: Rule] = [
        0x107296: Rule(.hexagon, -24, 11, 1, hexA, [
            0x85094b, 0x67a3, 0x7058, 0x2703, 0x9296, 0x307296, 0x107296, 0x9256, 0x85a3, 0x5058,
            0x4703, 0x2703, 0x4703, 0x107296, 0x9256, 0x85294b, 0x850941, 0x9296, 0x2705, 0x5058,
            0x7058, 0x67a3, 0x1072b6, 0x9296, 0x5058, 0x67a3, 0x2705, 0xa5294b, 0x9276, 0x85294b,
            0x9058, 0x87a3, 0x4703, 0x3a72b6]),
        0x1072b6: Rule(.hexagon, -29, 16, 1, hexA, [
            0x850941, 0x67a3, 0x7058, 0x4703, 0x9296, 0x307296, 0x1072b6, 0x9276, 0x85a3, 0x5058,
            0x4703, 0x2703, 0x4703, 0x107296, 0x9256, 0x85294b, 0x850941, 0x9296, 0x2705, 0x5058,
            0x7058, 0x67a3, 0x1072b6, 0x9296, 0x5058, 0x67a3, 0x2705, 0xa5294b, 0x9276, 0x85294b,
            0x9058, 0x87a3, 0x4703, 0x3a72b6]),
        0x307296: Rule(.hexagon, -15, 33, 1, hexA, [
            0x85094b, 0x67a3, 0x7058, 0x2703, 0x9296, 0x307296, 0x107296, 0x9256, 0x85a3, 0x5058,
            0x4703, 0x4703, 0x4703, 0x1072b6, 0x9276, 0x85294b, 0x850941, 0x9296, 0x2705, 0x5058,
            0x7058, 0x67a3, 0x3072b6, 0x9296, 0x5058, 0x67a3, 0x2705, 0xa5294b, 0x9276, 0x85294b,
            0x9058, 0x87a3, 0x4703, 0x3a72b6]),
        0x3072b6: Rule(.hexagon, -24, 34, 1, hexA, [
            0x850941, 0x67a3, 0x7058, 0x4703, 0x9296, 0x307296, 0x1072b6, 0x9276, 0x85a3, 0x5058,
            0x4703, 0x4703, 0x4703, 0x1072b6, 0x9276, 0x85294b, 0x850941, 0x9296, 0x2705, 0x5058,
            0x7058, 0x67a3, 0x3072b6, 0x9296, 0x5058, 0x67a3, 0x2705, 0xa5294b, 0x9276, 0x85294b,
            0x9058, 0x87a3, 0x4703, 0x3a72b6]),
        0x3a72b6: Rule(.hexagon, -27, 45, 1, hexA, [
            0x850941, 0x67a3, 0x7058, 0x4703, 0x9296, 0x307296, 0x1072b6, 0x9276, 0x85a3, 0x5058,
            0x4703, 0x4703, 0x4703, 0x1072b6, 0x9276, 0x85294b, 0x850941, 0x9296, 0x2705, 0x5058,
            0x7058, 0x67a3, 0x3a72b6, 0x9296, 0x5058, 0x67a3, 0x2705, 0xa5094b, 0x9276, 0x85294b,
            0x7058, 0x67a3, 0x4703, 0x3a72b6]),
        0x850941: Rule(.hexagon, -25, 46, 2, hexB, [
            0x4703, 0x7058, 0x67a3, 0x850941, 0x850941, 0x1072b6, 0x9276, 0x85a3, 0x5058, 0x4703,
            0x307296, 0x9296, 0x9296, 0x7058, 0x67a3, 0x67a3, 0x307296, 0xa5094b, 0x3a72b6, 0x9276,
            0x85a3, 0x5058, 0x4703, 0x9276, 0x85294b, 0x9296, 0xa5094b, 0x67a3, 0x2705, 0x5058,
            0x4703, 0x7058, 0x67a3, 0x3a72b6]),
        0x85094b: Rule(.hexagon, -17, 38, 2, hexB, [
            0x2703, 0x7058, 0x67a3, 0x850941, 0x85094b, 0x107296, 0x9256, 0x85a3, 0x5058, 0x4703,
            0x307296, 0x9296, 0x9296, 0x7058, 0x67a3, 0x67a3, 0x307296, 0xa5094b, 0x3a72b6, 0x9276,
            0x85a3, 0x5058, 0x4703, 0x9276, 0x85294b, 0x9296, 0xa5094b, 0x67a3, 0x2705, 0x5058,
            0x4703, 0x7058, 0x67a3, 0x3a72b6]),
        0x85294b: Rule(.hexagon, -21, 29, 2, hexB, [
            0x2703, 0x7058, 0x67a3, 0x850941, 0x85094b, 0x107296, 0x9256, 0x85a3, 0x5058, 0x4703,
            0x307296, 0x9296, 0x9296, 0x7058, 0x67a3, 0x67a3, 0x307296, 0xa5094b, 0x3a72b6, 0x9276,
            0x85a3, 0x5058, 0x4703, 0x9276, 0x85294b, 0x9296, 0xa5294b, 0x67a3, 0x2705, 0x5058,
            0x4703, 0x9058, 0x87a3, 0x3072b6]),
        0xa5094b: Rule(.hexagon, 1, 33, 2, hexB, [
            0x2703, 0x7058, 0x67a3, 0x850941, 0xa5094b, 0x107296, 0x9256, 0x85a3, 0x5058, 0x4703,
            0x307296, 0x9296, 0x9296, 0x9058, 0x87a3, 0x67a3, 0x307296, 0xa5294b, 0x3a72b6, 0x9276,
            0x85a3, 0x5058, 0x4703, 0x9276, 0x85294b, 0x9296, 0xa5094b, 0x67a3, 0x2705, 0x5058,
            0x4703, 0x7058, 0x67a3, 0x3a72b6]),
        0xa5294b: Rule(.hexagon, 3, 26, 2, hexB, [
            0x2703, 0x7058, 0x67a3, 0x850941, 0xa5094b, 0x107296, 0x9256, 0x85a3, 0x5058, 0x4703,
            0x307296, 0x9296, 0x9296, 0x9058, 0x87a3, 0x67a3, 0x307296, 0xa5294b, 0x3a72b6, 0x9276,
            0x85a3, 0x5058, 0x4703, 0x9276, 0x85294b, 0x9296, 0xa5294b, 0x67a3, 0x2705, 0x5058,
            0x4703, 0x9058, 0x87a3, 0x3072b6]),
        0x5058: Rule(.dodecRhomb, 16, 31, 1, rhombA, [
            0x67a3, 0x85094b, 0x9296, 0x307296, 0x2703, 0xa7a3, 0x0705, 0x9256, 0x85a3, 0x5058,
            0x1072b6, 0xa5294b, 0x0703]),
        0x7058: Rule(.dodecRhomb, 16, -6, 1, rhombA, [
            0x87a3, 0xa5094b, 0x9296, 0x307296, 0x2703, 0xa7a3, 0x0705, 0x9256, 0x85a3, 0x5058,
            0x1072b6, 0xa5294b, 0x0703]),
        0x9058: Rule(.dodecRhomb, 6, -13, 1, rhombA, [
            0xa7a3, 0xa5094b, 0x9296, 0x107296, 0x2703, 0xa7a3, 0x0705, 0x9256, 0x85a3, 0x5058,
            0x1072b6, 0xa5294b, 0x0703]),
        0x9256: Rule(.dodecRhomb, 4, -24, 1, rhombB, [
            0xa7a3, 0xa5094b, 0x9296, 0x107296, 0x0703, 0x9058, 0x87a3, 0x2705, 0xa5a3, 0x5058,
            0x1072b6, 0xa5294b, 0x0703]),
        0x9276: Rule(.dodecRhomb, 8, -35, 1, rhombB, [
            0xa7a3, 0xa5094b, 0x9296, 0x107296, 0x0703, 0x9058, 0x87a3, 0x2705, 0xa5a3, 0x5058,
            0x1072b6, 0x85294b, 0x2703]),
        0x9296: Rule(.dodecRhomb, -11, -67, 1, rhombB, [
            0xa7a3, 0xa5094b, 0x9296, 0x107296, 0x0703, 0x9058, 0x87a3, 0x2705, 0xa5a3, 0x5058,
            0x3072b6, 0x85294b, 0x4703]),
        0x0703: Rule(.dodecSquare, 13, 6, 2, squareA, [
            0x5058, 0x4703, 0x107296, 0x9256, 0x85294b, 0x3072b6, 0x9296, 0x850941, 0x5058]),
        0x0705: Rule(.dodecSquare, 21, 4, 2, squareA, [
            0x7058, 0x4703, 0x107296, 0x9256, 0x85294b, 0x307296, 0x9296, 0x850941, 0x5058]),
        0x2703: Rule(.dodecSquare, 8, -12, 2, squareA, [
            0x5058, 0x4703, 0x1072b6, 0x9276, 0x85294b, 0x3072b6, 0x9296, 0x850941, 0x5058]),
        0x2705: Rule(.dodecSquare, 18, -20, 2, squareA, [
            0x7058, 0x4703, 0x1072b6, 0x9276, 0x85294b, 0x307296, 0x9296, 0x850941, 0x5058]),
        0x4703: Rule(.dodecSquare, -8, -21, 2, squareA, [
            0x5058, 0x4703, 0x1072b6, 0x9296, 0x85094b, 0x3072b6, 0x9296, 0x850941, 0x5058]),
        0x67a3: Rule(.dodecSquare, -21, -8, 2, squareB, [
            0x5058, 0x5058, 0x67a3, 0x3072b6, 0xa5094b, 0x3a72b6, 0x9296, 0x85094b, 0x9296]),
        0x85a3: Rule(.dodecSquare, -20, 18, 2, squareB, [
            0x5058, 0x7058, 0x67a3, 0x307296, 0xa5094b, 0x3a72b6, 0x9276, 0x85294b, 0x9296]),
        0x87a3: Rule(.dodecSquare, -12, 8, 2, squareB, [
            0x5058, 0x7058, 0x67a3, 0x307296, 0xa5094b, 0x3a72b6, 0x9296, 0x85094b, 0x9296]),
        0xa5a3: Rule(.dodecSquare, 4, 21, 2, squareB, [
            0x5058, 0x9058, 0x67a3, 0x307296, 0xa5294b, 0x3a72b6, 0x9276, 0x85294b, 0x9296]),
        0xa7a3: Rule(.dodecSquare, 6, 13, 2, squareB, [
            0x5058, 0x9058, 0x67a3, 0x307296, 0xa5294b, 0x3a72b6, 0x9296, 0x85094b, 0x9296]),
    ]

    private static func read(_ parent: Tile) throws -> (Rule, Int) {
        let invalid = Failure("This tile’s keys, arrows or A1 lines do not form a Socolar motif. Check its markings before inflating.")
        let local = Tile(parent.kind, turn: parent.turn).carryingMarkings(of: parent)
        let marks = AmmannGrid(placed: [local]).decorations[0]
        let edges = local.edges, n = edges.count
        guard parent.kind.family == .socolar, marks.arrows.count == n else { throw invalid }
        var matched: (Rule, Int)?
        // Start at a source of the internal edge signs. On a rhomb
        // exactly one of the two acute tips gives a canonical code.
        for start in 0..<n where marks.arrows[start].edgeSign == 1 &&
            marks.arrows[(start+n-1) % n].edgeSign == -1 {
            let turn = edges[start].direction
            var code = 0
            for i in 0..<n {
                guard let key = marks.arrows[(start+i) % n].socolarKey else { throw invalid }
                code = 16*code + modulo(key-turn, 12)
            }
            guard let rule = rules[code], rule.kind == parent.kind else { continue }
            let reference = rule.tile(at: edges[start].a, turn: turn)
            let expected = AmmannGrid(placed: [reference]).decorations[0]
            guard (0..<n).allSatisfy({ marks.arrows[(start+$0) % n] == expected.arrows[$0] }),
                  AmmannGrid.sameBars(marks.segments, expected.segments) else { continue }
            guard matched == nil else {
                throw Failure("More than one Socolar substitution fits this tile’s markings. Inflation stopped without choosing one.")
            }
            matched = (rule, start)
        }
        guard let matched else { throw invalid }
        return matched
    }

    static let motifs = rules.values.map { $0.tile(at: .zero(order: 12), turn: 0) }

    static func inflate(_ tiles: [Tile]) throws -> [Tile] {
        var seen = [Tile: Tile]()
        var children = [Tile]()
        for parent in tiles {
            try Task.checkCancellation()
            let (rule, start) = try read(parent)
            let edge = parent.edges[start]
            let anchor = OtherTilings.scaled(edge.a)
            for (position, code) in zip(rule.positions, rule.codes) {
                let (a,b,c,d,k) = position
                let offset = Vertex(a,b,c,d,order: 12).rotated(by: edge.direction)
                guard let motif = rules[code] else { throw Failure("Missing Socolar child motif.") }
                let child = motif.tile(at: anchor + offset, turn: k + edge.direction)
                let footprint = child.matchingPose
                if let other = seen[footprint] {
                    guard other == child else {
                        throw Failure("Two Socolar parents give different markings to the same child. Check the shared keys before inflating.")
                    }
                } else {
                    seen[footprint] = child
                    children.append(child)
                }
            }
        }
        return children
    }
}
