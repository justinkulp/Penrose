import Foundation

/// P2/P3 markings shared by the renderer and boundary analysis.
public enum PenroseBars {
    private static let phi = (1 + CGFloat(5).squareRoot()) / 2
    /// Fraction from the tail for the bar perpendicular to a P3 single arrow.
    static let singleArrowFraction = 1 / (4 * phi)

    private static func point(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y))
    }

    public typealias Segment = (normal: Int, a: CGPoint, b: CGPoint)

    /// Each bar has two endpoints labelled by the same unoriented normal.
    /// Indices are in 36° increments modulo 5. Distances are fractions of
    /// the edge measured from the tail (P3) or T (P2).
    public static func segments(_ edges: [Edge], family: Family) -> [Segment] {
        guard family.isPenrose else { return [] }
        var first = [CGPoint?](repeating: nil, count: 5)
        var result = [Segment]()
        for edge in edges {
            let a = (edge.tag > 0 ? edge.a : edge.b).point
            let b = (edge.tag > 0 ? edge.b : edge.a).point
            func mark(_ offset: Int, _ fraction: CGFloat) {
                let i = (edge.direction + offset + 5) % 5
                let p = point(a, b, fraction)
                if let q = first[i] {
                    result.append((i, q, p))
                } else {
                    first[i] = p
                }
            }
            if family == .rhombs {
                if abs(edge.tag) == 1 {
                    mark(0, singleArrowFraction)
                    mark(-2, 0.5)
                    mark(2, 0.5)
                } else {
                    mark(-4, 1 - phi / 2)
                    mark(4, 1 - phi / 2)
                }
            } else if abs(edge.tag) == 1 {
                // P2 long edges carry two lines with normals ±36° away.
                mark(-1, 1 - phi / 2)
                mark(1, 1 - phi / 2)
            } else {
                mark(0, 0.25)
            }
        }
        return result
    }
}
