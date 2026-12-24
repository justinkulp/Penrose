/// One mark on a cut polygon edge. A positive tag points from a to b,
/// and the absolute value counts chevrons. Conversion uses these to prune candidate poses.
public struct BoyleArrow: Sendable {
    public enum Ink: Sendable { case black, cyan, purple, red }
    public let ink: Ink
    public let tag: Int
}

public extension Tile {
    /// In the same counterclockwise order as `edges` for every rotation.
    var boyleArrows: [BoyleArrow] {
        switch kind {
        case .c4Square: return C4Arrows.square
        case .c4Rhomb: return mirrored ? C4Arrows.reflected : C4Arrows.rhomb
        case .c4Octagon: return C4Arrows.octagon
        case .f4Square: return F4Arrows.square[mirrored]
        case .f4TriangleA: return F4Arrows.triangleA[mirrored]
        case .f4TriangleB: return F4Arrows.triangleB[mirrored]
        case .f4Hexagon: return F4Arrows.hexagon[mirrored]
        case .f4Dodecagon: return F4Arrows.dodecagon[mirrored]
        default: return []
        }
    }
}

// Bottom row of C4tiles5. Each long side has a double arrow, followed by
// one single arrow per chord of the cut. Octagons start on the +x ray.
private enum C4Arrows {
    static let square = black([-2, 1,-1,  2, 1,-1,  2, 1,-1, -2, 1,-1])
    static let rhomb = black([2, 1,-1,-1, -2, 1,  2, 1, 1,-1, -2,-1])
    static let octagon = black([-1, 1,-1, 1, 1,-1, 1,-1])

    // Reflection in the sheet's vertical axis takes edge i to (4−i) mod 12
    // and reverses traversal. Only the two middle cut arrows change.
    static let reflected = black(rhomb.indices.map { -rhomb[(16 - $0) % 12].tag })

    private static func black(_ tags: [Int]) -> [BoyleArrow] {
        tags.map { BoyleArrow(ink: .black, tag: $0) }
    }
}

// Bottom row of F4tiles2. An unarrowed chord still carries an ink color.
// Each parent row starts at a black side and runs through its corner cut.
private struct F4Arrows {
    private let front, back: [BoyleArrow]

    private init(_ marks: [BoyleArrow], reflectedFirst: Int = 0) {
        front = marks
        // Reflection reverses traversal and sends edge 0 to reflectedFirst.
        back = marks.indices.map { i in
            let mark = marks[(reflectedFirst + marks.count - i) % marks.count]
            return BoyleArrow(ink: mark.ink, tag: -mark.tag)
        }
    }

    subscript(mirrored: Bool) -> [BoyleArrow] { mirrored ? back : front }

    static let square = F4Arrows([
        .black( 1), .cyan(), .cyan(-1), .cyan(),
        .black( 1), .cyan(), .cyan(-1), .cyan(),
        .black(-1), .cyan(), .cyan( 1), .cyan(),
        .black(-1), .cyan(), .cyan( 1), .cyan()
    ])

    static let triangleA = F4Arrows([
        .black(-1), .purple(), .purple(-1),
        .black(-1), .purple(1), .purple(),
        .black( 1), .purple(1), .purple()
    ])

    static let triangleB = F4Arrows([
        .black(-1), .red(), .red(-1),
        .black(-1), .purple(1), .purple(),
        .black( 1), .red(1), .red()
    ])

    static let hexagon = F4Arrows([
        .black(-1), .cyan(), .cyan( 1), .cyan(), .red(1), .red(),
        .black( 1), .cyan(), .cyan( 1), .cyan(),
        .black(-1), .cyan(), .cyan( 1), .cyan(), .red(1), .red(),
        .black( 1), .cyan(), .cyan(-1), .cyan(),
        .black(-1), .red(), .red(-1), .cyan(), .cyan(-1), .cyan(),
        .black( 1), .cyan(), .cyan(-1), .cyan()
    ], reflectedFirst: 26)

    // Reflecting in the local y-axis takes ray i to 6−i, hence edge i to 5−i.
    static let dodecagon = F4Arrows([
        .cyan(), .purple(1), .purple(), .red(), .red(-1), .cyan(),
        .cyan(-1), .cyan(), .purple(), .purple(-1), .cyan(), .cyan(1)
    ], reflectedFirst: 5)
}

private extension BoyleArrow {
    static func black(_ tag: Int) -> Self { Self(ink: .black, tag: tag) }
    static func cyan(_ tag: Int = 0) -> Self { Self(ink: .cyan, tag: tag) }
    static func purple(_ tag: Int = 0) -> Self { Self(ink: .purple, tag: tag) }
    static func red(_ tag: Int = 0) -> Self { Self(ink: .red, tag: tag) }
}
