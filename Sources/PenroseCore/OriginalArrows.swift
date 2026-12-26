import Foundation

/// One fixed mark at the start of each CCW edge. Strict placement checks
/// the shared vertex key and the edge sign alongside the A1 crossings.
public struct OriginalArrow: Equatable, Sendable {
    /// +1 points along the CCW walk, −1 against it.
    public let edgeSign: Int
    /// Octagonal key or Socolar dual triangle sink, in half-steps (π / order).
    public let vertexDirection: Int
    /// Rotation in 30° steps of the complete Socolar vertex key in Fig. 1.20
    /// of Steurer & Deloudi. The tile shows only its angular sector.
    public let socolarKey: Int?

    /// Socolar's key is the complete radial word. A native point contact
    /// can have that same word even when the F4 spokes disagree. The dual
    /// sink is checked separately when a common F4 triangle is required.
    public func sharesVertexKey(with other: OriginalArrow) -> Bool {
        if socolarKey != nil || other.socolarKey != nil { return socolarKey == other.socolarKey }
        return vertexDirection == other.vertexDirection
    }
}

/// Gähler, Matching rules for quasicrystals (1993), §3, Figs. 1–2.
/// Use the side of the bond bisector for edge arrows and the octagonal
/// sector for the Ammann key. Socolar uses a separate dual construction.
struct ArrowFit {
    private let shift: CGPoint
    private let m, n: Int

    init(phase: CGPoint, m: Int, n: Int, turn: Int, order: Int) {
        self.m = m
        self.n = n
        // Resolve singular directions with one infinitesimal translation
        // for the entire component. Rotate that choice with a free tile.
        let r = Vertex.unit((order / 2 - 1) * turn, order: order).point
        shift = CGPoint(x: phase.x + 1e-11 * (r.x - 0.31 * r.y),
                        y: phase.y + 1e-11 * (r.y + 0.31 * r.x))
    }

    // Internal embedding, ζ ↦ ζ³ or ζ⁵. Subtract the fit origin first.
    static func internalPoint(_ vertex: Vertex) -> CGPoint {
        let q = vertex.coefficients
        let u = vertex.order == 8 ? Vertex(q[0], q[3], -q[2], q[1], order: 8)
                                 : Vertex(q[0]+q[2], -q[1], -q[2], q[1]+q[3], order: 12)
        return u.point
    }

    func marks(_ ring: [Vertex]) -> [OriginalArrow] {
        let internalPoints = ring.map { vertex -> CGPoint in
            let p = Self.internalPoint(vertex)
            return CGPoint(x: p.x + shift.x, y: p.y + shift.y)
        }
        return ring.indices.map { i in
            let a = internalPoints[i], b = internalPoints[(i+1) % ring.count]
            // 2 midpoint · (b−a) = |b|² − |a|², antisymmetric across a seam.
            let sign = b.x*b.x + b.y*b.y > a.x*a.x + a.y*a.y ? 1 : -1
            if ring[i].order == 8 {
                let sector = Int((atan2(a.y, a.x) * 4 / .pi).rounded())
                return OriginalArrow(edgeSign: sign, vertexDirection: 2 * modulo(3 * sector, 8), socolarKey: nil)
            }
            let (sink, key) = dualDirections(ring[i], a)
            return OriginalArrow(edgeSign: sign, vertexDirection: sink, socolarKey: key)
        }
    }

    /// In the square–triangle–shield dual, a Socolar vertex is the center
    /// of a triangle. Preserve the old F4 sink for conversion. The vertex
    /// key also distinguishes the two possible orders of the other tips.
    private func dualDirections(_ v: Vertex, _ p: CGPoint) -> (Int, Int) {
        let q = v.coefficients
        let i = modulo(m + q[0] - q[2], 3), j = modulo(n + q[1] - q[3], 3)
        // Triangle corners have residues (0,0). The three displacements
        // ζᵏ(1−ζ) taking (i,j) there differ by rotations through 120°.
        let start = (i == 2 ? 0 : 2) + (i == j ? 1 : 0)
        var best = CGFloat.infinity, worst = -CGFloat.infinity
        var direction = 0, far = 0
        for k in stride(from: start, to: 12, by: 4) {
            let u = (Vertex.unit(5*k, order: 12) - Vertex.unit(5*(k+1), order: 12)).point
            let score = p.x*u.x + p.y*u.y
            if score < best {
                best = score
                direction = modulo(2*k - 5, 24)
            }
            if score > worst {
                worst = score
                far = modulo(2*k - 5, 24)
            }
        }
        // Orient the radial word 0−0+0+0+0−0−. Exchanging the other
        // two tips rotates that word by two sectors while preserving the sink.
        let offset = modulo(far - direction, 24) == 8 ? 9 : 11
        return (direction, (direction / 2 + offset) % 12)
    }
}
