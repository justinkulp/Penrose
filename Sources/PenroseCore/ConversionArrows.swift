import Foundation

/// Local evidence on one recovered face, in counterclockwise edge order.
/// Read a vertex key at each corner. C4 also supplies each edge sign.
struct ConversionArrows {
    let keys: [Int]
    let signs: [Int]?
    var socolarKeys: [Int]? = nil

    /// The three long F4 arrows order the tips from farthest (source) to
    /// closest (sink) in internal space. Undo the +15° similarity. Which
    /// side of the sink carries the source selects the full vertex key.
    static func triangleKey(_ marks: [BoyleArrow], turn: Int) -> (sink: Int, rotation: Int)? {
        guard marks.count == 9 else { return nil }
        var sink: Int?, source: Int?
        for i in 0..<3 {
            let outgoing = marks[3*i].tag, incoming = marks[(3*i+6)%9].tag
            if outgoing < 0 && incoming > 0 { sink = i }
            if outgoing > 0 && incoming < 0 { source = i }
        }
        guard let sink, let source else { return nil }
        let ray = (2*turn + 8*sink + 1) % 24
        let offset = (sink+1) % 3 == source ? 9 : 11
        return (ray, (ray/2 + offset) % 12)
    }

    func agrees(with tile: Tile) -> Bool {
        let marks = AmmannGrid(placed: [tile]).decorations[0].arrows
        if let socolarKeys, marks.compactMap(\.socolarKey) != socolarKeys { return false }
        return marks.map(\.vertexDirection) == keys && (signs == nil || marks.map(\.edgeSign) == signs)
    }

    #if DEBUG
    // Independent projection check in the test suite.
    typealias Vector = SIMD2<Double>

    private static func dot(_ p: Vector, _ q: Vector) -> Double { p.x*q.x + p.y*q.y }

    /// Intersect a convex polygon with u · w < b in internal space.
    static func clip(_ polygon: [Vector], _ u: Vector, _ b: Double) -> [Vector] {
        guard var p = polygon.last else { return [] }
        var result = [Vector]()
        for q in polygon {
            let a = dot(u, p) - b, z = dot(u, q) - b
            if (a < 0) != (z < 0) { result.append(p + (q-p) * (a/(a-z))) }
            if z < 0 { result.append(q) }
            p = q
        }
        return result
    }

    /// Invert the existing ArrowFit on this footprint. An arbitrary common
    /// window fit can change the keys when unrelated faces are reordered.
    /// Distinct interior shifts giving the same painted tile are equivalent.
    func regions(for face: Tile) -> (cells: [[Vector]], m: Int, n: Int)? {
        let order = face.kind.family.order
        let ring = Tile(face.kind, turn: face.turn).vertices
        if let socolarKeys, socolarKeys.count != ring.count { return nil }
        func vector(_ p: CGPoint) -> Vector { Vector(p.x, p.y) }
        func unit(_ k: Int) -> Vector { vector(Vertex.unit(k, order: order).point) }
        let points = ring.map { vector(ArrowFit.internalPoint($0)) }
        var polygon = [Vector(-4,-4), Vector(4,-4), Vector(4,4), Vector(-4,4)]
        var m = 1, n = 1
        for (i, p) in points.enumerated() {
            // Each comparison in ArrowFit at p + w is a half-plane in w.
            func constrain(_ u: Vector) {
                polygon = Self.clip(polygon, u, -Self.dot(u, p))
            }
            if order == 8 {
                // 3 is its own inverse mod 8. The chosen sector's axis
                // has a larger dot product than either adjacent axis.
                let k = 3 * (keys[i] / 2)
                constrain(unit(k+1) - unit(k))
                constrain(unit(k-1) - unit(k))
            } else {
                // Undo dualDirections. The winning ray gives both residues
                // and minimizes the dot product among three triangle tips.
                let k = (keys[i] + 5) % 24 / 2
                let a = k % 4 < 2 ? 2 : 1
                let b = k.isMultiple(of: 2) ? 3-a : a
                if i == 0 { m = a; n = b }
                let q = ring[i].coefficients
                guard modulo(m + q[0] - q[2], 3) == a,
                      modulo(n + q[1] - q[3], 3) == b else { return nil }
                func tip(_ j: Int) -> Vector { unit(5*j) - unit(5*(j+1)) }
                constrain(tip(k) - tip(k+4))
                constrain(tip(k) - tip(k+8))
                if let socolarKeys {
                    // The remaining two tips must occur in the same order.
                    let offset = modulo(socolarKeys[i] - keys[i]/2, 12)
                    guard offset == 9 || offset == 11 else { return nil }
                    let far = offset == 9 ? 4 : 8
                    constrain(tip(k + 12 - far) - tip(k + far))
                }
            }
        }
        guard OtherTilings.visitWindows(ring, m: m, n: n, { axis, bound in
            polygon = Self.clip(polygon, unit(axis), bound)
            return polygon.count >= 3
        }) else { return nil }

        // An edge sign is sign((w + p) · e + 1/2). Keep both sides when
        // the sign is unknown and let the independent line check decide.
        var cells = [polygon]
        for (i, p) in points.enumerated() {
            let e = points[(i+1) % points.count] - p
            let options = signs.map { [$0[i]] } ?? [-1, 1]
            var next = [[Vector]]()
            for cell in cells {
                for sign in options {
                    let s = Double(sign)
                    let part = Self.clip(cell, -s * e, s * (0.5 + Self.dot(p, e)))
                    guard part.count >= 3 else { continue }
                    var area = 0.0
                    for j in 1..<(part.count - 1) {
                        let a = part[j] - part[0], b = part[j+1] - part[0]
                        area += a.x*b.y - a.y*b.x
                    }
                    if area > 1e-10 { next.append(part) }
                }
            }
            cells = next
        }
        return (cells, m, n)
    }

    #endif
}
