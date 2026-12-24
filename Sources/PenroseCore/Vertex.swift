import Foundation

/// a + bζ + cζ² + dζ³ in the integral basis of ζ = exp(2πi / order).
/// All three supported cyclotomic fields have degree four.
public struct Vertex: Hashable, Codable, Sendable {
    private let a, b, c, d: Int
    public let order: Int

    public init(_ a: Int, _ b: Int, _ c: Int, _ d: Int, order: Int = 10) {
        precondition(order == 8 || order == 10 || order == 12)
        self.a = a
        self.b = b
        self.c = c
        self.d = d
        self.order = order
    }

    public var coefficients: [Int] { [a, b, c, d] }
    public static let zero = Vertex(0, 0, 0, 0)
    public static func zero(order: Int) -> Vertex { Vertex(0, 0, 0, 0, order: order) }

    private static func roots(_ order: Int) -> [Vertex] {
        var first = [
            Vertex(1, 0, 0, 0, order: order), Vertex(0, 1, 0, 0, order: order),
            Vertex(0, 0, 1, 0, order: order), Vertex(0, 0, 0, 1, order: order)
        ]
        // Φ₈ = x⁴ + 1, Φ₁₀ = x⁴ − x³ + x² − x + 1, Φ₁₂ = x⁴ − x² + 1.
        if order == 10 { first.append(Vertex(-1, 1, -1, 1)) }
        if order == 12 {
            first += [Vertex(-1, 0, 1, 0, order: 12), Vertex(0, -1, 0, 1, order: 12)]
        }
        return first + first.map { .zero(order: order) - $0 }
    }

    private static let eighth = roots(8)
    private static let tenth = roots(10)
    private static let twelfth = roots(12)

    public static func unit(_ i: Int, order: Int = 10) -> Vertex {
        switch order {
        case 8: return eighth[modulo(i, 8)]
        case 10: return tenth[mod10(i)]
        case 12: return twelfth[modulo(i, 12)]
        default: preconditionFailure("Unsupported lattice")
        }
    }

    /// Multiplication by ζᵗ in the integral basis, with no screen-space rounding.
    public func rotated(by turns: Int) -> Vertex {
        let k = modulo(turns, order)
        if k == 0 { return self }
        let x = Vertex.unit(k, order: order), y = Vertex.unit(k+1, order: order)
        let z = Vertex.unit(k+2, order: order), w = Vertex.unit(k+3, order: order)
        func component(_ r: Int, _ s: Int, _ t: Int, _ u: Int) -> Int {
            a*r + b*s + c*t + d*u
        }
        return Vertex(component(x.a,y.a,z.a,w.a), component(x.b,y.b,z.b,w.b),
                      component(x.c,y.c,z.c,w.c), component(x.d,y.d,z.d,w.d), order: order)
    }

    /// At orders 8 and 12, ζ + ζ⁻¹ is √2 and √3 respectively.
    static func radialOffsets(order: Int, integer: Int, radical: Int) -> [Vertex] {
        (0..<order).map { k in
            let u = unit(k, order: order)
            let v = unit(k-1, order: order) + unit(k+1, order: order)
            return Vertex(integer*u.a + radical*v.a, integer*u.b + radical*v.b,
                          integer*u.c + radical*v.c, integer*u.d + radical*v.d, order: order)
        }
    }

    private static func commonOrder(_ x: Vertex, _ y: Vertex) -> Int {
        if x.order == y.order { return x.order }
        // The default .zero may seed a reduction in any lattice.
        if x == .zero { return y.order }
        precondition(y == .zero, "Cannot add vertices from different lattices")
        return x.order
    }

    public static func + (x: Vertex, y: Vertex) -> Vertex {
        Vertex(x.a + y.a, x.b + y.b, x.c + y.c, x.d + y.d, order: commonOrder(x, y))
    }

    public static func - (x: Vertex, y: Vertex) -> Vertex {
        Vertex(x.a - y.a, x.b - y.b, x.c - y.c, x.d - y.d, order: commonOrder(x, y))
    }

    private static let alpha = (sqrt(5.0) - 1) / 2
    private static let sin72 = sqrt(1 - alpha * alpha / 4)

    public var point: CGPoint {
        switch order {
        case 8:
            let s = sqrt(2.0) / 2
            return CGPoint(x: Double(a) + Double(b - d) * s,
                           y: Double(c) + Double(b + d) * s)
        case 12:
            let s = sqrt(3.0) / 2
            return CGPoint(x: Double(2 * a + c) / 2 + Double(b) * s,
                           y: Double(2 * d + b) / 2 + Double(c) * s)
        default:
            return CGPoint(x: Double(a) + (Double(b) + Double(b + c - d) * Self.alpha) / 2,
                           y: (Double(c + d) + Double(b) * Self.alpha) * Self.sin72)
        }
    }

    /// Free drops use a fine grid. Snapped drops use exact vertex differences instead.
    public static func near(_ p: CGPoint, order: Int = 10) -> Vertex {
        func index(_ v: Double, _ step: Double) -> Int {
            let scaled = (v / step).rounded()
            return Int(max(-1e10, min(1e10, scaled)))
        }
        if order == 8 {
            // (√2 − 1)⁷ and its quarter turn. √2 = ζ − ζ³.
            let step = 169 * sqrt(2.0) - 239
            let i = index(p.x, step), j = index(p.y, step)
            return Vertex(-239 * i, 169 * (i + j), -239 * j, 169 * (j - i), order: 8)
        }
        if order == 12 {
            // (2 − √3)⁵ and its quarter turn. √3 = 2ζ − ζ³.
            let step = 362 - 209 * sqrt(3.0)
            let i = index(p.x, step), j = index(p.y, step)
            return Vertex(362 * i + 209 * j, -418 * i, -418 * j, 209 * i + 362 * j, order: 12)
        }
        // α¹² = 89 − 144α, α = ζ² − ζ³. Basis vectors are α¹² and α¹² ζ².
        let step = 89 - 144 * alpha
        let y = p.y / sin72
        let x = p.x - y * alpha / 2
        let i = index(x, step), j = index(y, step)
        return Vertex(89 * i, -144 * j, 233 * j - 144 * i, 144 * (i - j))
    }

    /// Signed side of an oriented edge, with self measured from its tail.
    func side(of edge: Edge) -> Int {
        side(of: edge.direction, directionOrder: edge.directionOrder)
    }

    func side(of direction: Int, directionOrder: Int) -> Int {
        if directionOrder == order { return side(of: direction) }
        precondition(directionOrder == 2*order && (order == 8 || order == 12))
        let index = modulo(direction, directionOrder)
        if index.isMultiple(of: 2) { return side(of: index / 2) }

        // The half-step ray between ζᵏ and ζᵏ⁺¹ points along ζᵏ(1+ζ).
        // Move the conjugate factor onto the displacement, staying in Z[ζ].
        let sum = Vertex(a+b, b+c + (order == 12 ? a : 0), c+d, d-a, order: order)
        return sum.side(of: index / 2)
    }

    /// Sign of det(ζ^direction, self). Use twice the determinant for orders
    /// 8 and 12, and divide by sin(72°) for order 10.
    func side(of direction: Int) -> Int {
        let k = modulo(direction, order)
        if k >= order / 2 { return -side(of: k - order / 2) }
        if order == 8 {
            switch k {
            case 0: return radicalSign(2*c, b + d, 2)
            case 1: return radicalSign(2*d, c - a, 2)
            case 2: return radicalSign(-2*a, d - b, 2)
            default: return radicalSign(-2*b, -a - c, 2)
            }
        }
        if order == 12 {
            switch k {
            case 0: return radicalSign(2*d + b, c, 3)
            case 1: return radicalSign(c - a, d, 3)
            case 2: return radicalSign(d - b, -a, 3)
            case 3: return radicalSign(-2*a - c, -b, 3)
            case 4: return radicalSign(-2*b - d, -a - c, 3)
            default: return radicalSign(-a - 2*c, -b - d, 3)
            }
        }
        switch k {
        case 0: return sign(c + d, b)
        case 1: return sign(d, c - a)
        case 2: return sign(-a, d - b)
        case 3: return sign(-a - b, -c)
        default: return sign(-b - c, -a - d)
        }
    }

    /// Sign of u + v√n. The input coordinate cap leaves space for n|v|.
    private func radicalSign(_ u: Int, _ v: Int, _ n: UInt) -> Int {
        if v == 0 || u.signum() == v.signum() { return u.signum() }
        if u.magnitude <= v.magnitude { return v.signum() }
        let left = u.magnitude.multipliedFullWidth(by: u.magnitude)
        let right = v.magnitude.multipliedFullWidth(by: n * v.magnitude)
        return left > right ? u.signum() : v.signum()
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
        let a = try integer(), b = try integer(), c = try integer(), d = try integer()
        // Penrose retains the original four-coefficient document format.
        let order = input.isAtEnd ? 10 : try input.decode(Int.self)
        guard input.isAtEnd, order == 8 || order == 10 || order == 12 else {
            throw DecodingError.dataCorruptedError(in: input, debugDescription: "Unsupported lattice")
        }
        self.init(a, b, c, d, order: order)
    }

    public func encode(to encoder: Encoder) throws {
        var output = encoder.unkeyedContainer()
        for coefficient in coefficients { try output.encode(coefficient) }
        if order != 10 { try output.encode(order) }
    }
}

func modulo(_ n: Int, _ order: Int) -> Int {
    let i = n % order
    return i < 0 ? i + order : i
}

func mod10(_ n: Int) -> Int { modulo(n, 10) }

extension Vertex {
    /// The widest new tile is a diameter-two hexagon. For P2/P3, separation
    /// exceeding 4 sin(72°) > 2φ along either projection suffices.
    var isDistant: Bool {
        if order == 8 {
            return radicalSign(2*c - 8, b + d, 2) > 0 || radicalSign(2*c + 8, b + d, 2) < 0 ||
                   radicalSign(2*a - 8, b - d, 2) > 0 || radicalSign(2*a + 8, b - d, 2) < 0
        }
        if order == 12 {
            return radicalSign(2*d + b - 8, c, 3) > 0 || radicalSign(2*d + b + 8, c, 3) < 0 ||
                   radicalSign(2*a + c - 8, b, 3) > 0 || radicalSign(2*a + c + 8, b, 3) < 0
        }
        return sign(c + d - 4, b) > 0 || sign(c + d + 4, b) < 0 ||
               sign(-a - 4, d - b) > 0 || sign(-a + 4, d - b) < 0
    }
}
