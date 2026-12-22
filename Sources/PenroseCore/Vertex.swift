import Foundation

/// a + bζ + cζ² + dζ³, with ζ = exp(iπ/5). The four coefficients are unique.
public struct Vertex: Hashable, Codable, Sendable {
    private let a, b, c, d: Int

    public init(_ a: Int, _ b: Int, _ c: Int, _ d: Int) {
        self.a = a
        self.b = b
        self.c = c
        self.d = d
    }

    public var coefficients: [Int] { [a, b, c, d] }
    public static let zero = Vertex(0, 0, 0, 0)

    private static let units: [Vertex] = {
        let first = [
            Vertex(1, 0, 0, 0), Vertex(0, 1, 0, 0), Vertex(0, 0, 1, 0),
            Vertex(0, 0, 0, 1), Vertex(-1, 1, -1, 1)
        ]
        return first + first.map { .zero - $0 }
    }()

    public static func unit(_ i: Int) -> Vertex { units[mod10(i)] }

    public static func + (x: Vertex, y: Vertex) -> Vertex {
        Vertex(x.a + y.a, x.b + y.b, x.c + y.c, x.d + y.d)
    }

    public static func - (x: Vertex, y: Vertex) -> Vertex {
        Vertex(x.a - y.a, x.b - y.b, x.c - y.c, x.d - y.d)
    }

    private static let alpha = (sqrt(5.0) - 1) / 2
    private static let sin72 = sqrt(1 - alpha * alpha / 4)

    public var point: CGPoint {
        CGPoint(x: Double(a) + (Double(b) + Double(b + c - d) * Self.alpha) / 2,
                y: (Double(c + d) + Double(b) * Self.alpha) * Self.sin72)
    }

    /// Free drops use a fine oblique grid. Snapped drops use exact vertex differences instead.
    public static func near(_ p: CGPoint) -> Vertex {
        // α¹² = 89 − 144α, α = ζ² − ζ³. Basis vectors are α¹² and α¹² ζ².
        let step = 89 - 144 * alpha
        let y = p.y / sin72
        let x = p.x - y * alpha / 2
        func index(_ v: Double) -> Int {
            let scaled = (v / step).rounded()
            return Int(max(-1e10, min(1e10, scaled)))
        }
        let i = index(x), j = index(y)
        return Vertex(89 * i, -144 * j, 233 * j - 144 * i, 144 * (i - j))
    }

    /// Sign of det(ζ^direction, self). Dividing by sin(72°) leaves u + vα.
    func side(of direction: Int) -> Int {
        switch mod10(direction) {
        case 0: return sign(c + d, b)
        case 1: return sign(d, c - a)
        case 2: return sign(-a, d - b)
        case 3: return sign(-a - b, -c)
        case 4: return sign(-b - c, -a - d)
        default: return -side(of: mod10(direction) - 5)
        }
    }

    private func sign(_ u: Int, _ v: Int) -> Int {
        if u == 0 { return v.signum() }
        if u.magnitude >= v.magnitude || u.signum() == v.signum() { return u.signum() }
        // Opposite signs, |u| < |v|. Compare |u|/|v| with the positive
        // root of t² + t − 1 = 0. Full-width products avoid overflow.
        let left = u.magnitude.multipliedFullWidth(by: u.magnitude)
        let right = v.magnitude.multipliedFullWidth(by: v.magnitude - u.magnitude)
        return left > right ? u.signum() : v.signum()
    }

    public init(from decoder: Decoder) throws {
        var input = try decoder.unkeyedContainer()
        func integer() throws -> Int {
            let n = try input.decode(Int.self)
            // Leave ample headroom for differences and linear combinations.
            guard n.magnitude <= 1 << 48 else {
                throw DecodingError.dataCorruptedError(in: input, debugDescription: "Coordinate out of range")
            }
            return n
        }
        try self.init(integer(), integer(), integer(), integer())
        guard input.isAtEnd else {
            throw DecodingError.dataCorruptedError(in: input, debugDescription: "Expected four coefficients")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var output = encoder.unkeyedContainer()
        for coefficient in coefficients { try output.encode(coefficient) }
    }
}

func mod10(_ n: Int) -> Int {
    let i = n % 10
    return i < 0 ? i + 10 : i
}

extension Vertex {
    /// Either projected separation exceeds 4 sin(72°) > 2φ.
    var isDistant: Bool {
        sign(c + d - 4, b) > 0 || sign(c + d + 4, b) < 0 ||
        sign(-a - 4, d - b) > 0 || sign(-a + 4, d - b) < 0
    }
}
