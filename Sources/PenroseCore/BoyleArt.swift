import Foundation

/// A tile-local stroke in board coordinates. Display colors and visibility
/// never enter the geometry.
public struct BoyleLine: Sendable {
    public let a, b: CGPoint
    public let isRed: Bool
}

public extension Tile {
    var boyleLines: [BoyleLine] {
        guard let rotations = BoyleArt.catalogue[kind] else { return [] }
        let shift = origin.point
        return rotations[poseIndex].map { line in
            BoyleLine(a: CGPoint(x: line.a.x + shift.x, y: line.a.y + shift.y),
                      b: CGPoint(x: line.b.x + shift.x, y: line.b.y + shift.y),
                      isRed: line.isRed)
        }
    }
}

/// Local frames follow the polygonal rows of C4tiles5 and F4tiles2.
/// Latham Boyle’s later C4 and F4 markings use two distinct patterns.
/// These are reconstructed motifs, not a proof of global extendibility.
private enum BoyleArt {
    static let catalogue: [Kind: [[BoyleLine]]] = {
        var result: [Kind: [[BoyleLine]]] = [:]
        for kind in Kind.allCases where kind.family.isBoyle {
            let sides = kind.canMirror ? [false, true] : [false]
            result[kind] = sides.flatMap { mirrored -> [[BoyleLine]] in
                let tile = Tile(kind, mirrored: mirrored)
                let lines = kind.family == .boyleC4 ? c4(tile) : f4(tile)
                return (0..<kind.family.order).map { turn in
                    let angle = CGFloat(turn) * 2 * .pi / CGFloat(kind.family.order)
                    let c = cos(angle), s = sin(angle)
                    func rotate(_ p: CGPoint) -> CGPoint {
                        CGPoint(x: c*p.x - s*p.y, y: s*p.x + c*p.y)
                    }
                    return lines.map { BoyleLine(a: rotate($0.a), b: rotate($0.b), isRed: $0.isRed) }
                }
            }
        }
        return result
    }()

    private static func c4(_ tile: Tile) -> [BoyleLine] {
        let r = tile.kind.family.vertexRadius
        let center = tile.center
        let angle: CGFloat = tile.kind == .c4Rhomb ? .pi/8 : 0
        let c = cos(angle), s = sin(angle)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + c*x + s*y, y: center.y + s*x - c*y)
        }
        var result = [BoyleLine]()
        func add(_ red: Bool, _ p: CGPoint, _ q: CGPoint) {
            result.append(BoyleLine(a: p, b: q, isRed: red))
        }
        func polar(_ i: Int, _ radius: CGFloat) -> CGPoint {
            let a = CGFloat(i) * .pi/4
            return point(radius*cos(a), radius*sin(a))
        }
        if tile.kind != .c4Octagon {
            for e in tile.edges where e.direction.isMultiple(of: 2) {
                add(true, e.a.point, e.b.point)
            }
        }
        switch tile.kind {
        case .c4Square:
            let d = 0.5 - r / sqrt(2)
            add(true, point(-r,-0.5), point(-r,0.5))
            add(true, point(-0.5,-r), point(0.5,-r))
            add(true, point(-d,-d), point(d,d))
            add(true, point(-d,d), point(d,-d))
            for i in 0..<8 { add(false, polar(i,0.5), polar(i+3,0.5)) }
        case .c4Rhomb:
            let u = s / 2, v = r*s, w = c / 2, d = sqrt(2)*u
            let x = tile.mirrored ? v : -v
            add(false, point(x,-u), point(x,u))
            add(false, point(-2*w+u,-v), point(2*w-u,-v))
            for x: CGFloat in [-1,1] {
                add(false, point(x*w,-u), point(x*w,u))
                for y: CGFloat in [-1,1] {
                    add(true, point(x*v,y*u), point(x*d,-y*d))
                    add(false, point(x*v,y*u), point(x*w,-y*u))
                }
            }
        case .c4Octagon:
            for i in 0..<4 { add(true, polar(i,r), polar(i+4,r)) }
            for (i,j) in [(6,3),(6,1),(4,1),(0,3)] { add(false, polar(i,r), polar(j,r)) }
        default: break
        }
        return result
    }

    /// Offsets in units of the uncut parent edge. Each row is one
    /// unoriented direction in 30° steps. In the reference sheets y points
    /// down and the local normal is (-sin θ, cos θ). The numbers below
    /// are idealizations of the measured offsets using the two gap pairs.
    private static func f4(_ tile: Tile) -> [BoyleLine] {
        let p: CGFloat = sin(CGFloat.pi/12)
        let h: CGFloat = sqrt(3)/4
        let d: CGFloat = 0.5 - h
        let a = p * 2*h, b = a+p, c = b+sqrt(0.5)
        let vertical = tile.mirrored ? d : -d
        let red: [[CGFloat]], blue: [[CGFloat]]
        let hex = tile.kind == .f4Hexagon
        switch tile.kind {
        case .f4Square:
            let pair: [CGFloat] = [-p/2, p/2], q: [CGFloat] = [-0.25,0.25]
            red = [pair,[-a],pair,pair,[a],pair]
            blue = [[-h,-d,h],q,q,[-h,vertical,h],q,q]
        case .f4TriangleA, .f4TriangleB:
            let e = a/3, f = h/3
            red = [[e],[-e],[-e],[e],[e],[-e]]
            let top = tile.kind == .f4TriangleB ? [d-2*f,f] : [f]
            blue = [top,[-d],[-f],[vertical],[f],[d]]
        case .f4Dodecagon, .f4DodecagonB:
            red = [[a],[-a],[a],[-a],[a],[-a]]
            // Both handed arrangements occur around identical red stars
            // in the F4 patch. Their fourth blue line lies on opposite sides.
            let offset = tile.kind == .f4Dodecagon ? d : -d
            blue = [[-d],[d],[-d],[offset],[d],[-d]]
        case .f4Hexagon:
            // The six-corner piece is referenced to its top parent
            // vertex. Its first counterclockwise side runs down and left.
            red = [[b,c,c+p],[b,b+p,c+p],[a,b,c],[-b,tile.mirrored ? -a : a,b],
                   [-c,-b,-a],[-c-p,-b-p,-b]]
            let u = h+0.5, v = h+1, w = v+2*h-0.5
            blue = [[h,u,v,w],[d,h,u,v],[-h,-d,h,u],
                    [-u,-h,d,h],[-v,-u,-h,-d],[-w,-v,-u,-h]]
        default: return []
        }
        let center = hex ? tile.origin.point : tile.center
        let outline = tile.vertices.map(\.point)
        let rotation = hex ? CGFloat.pi*3/4 : 0
        var result = [BoyleLine]()
        for (isRed, groups) in [(true, red), (false, blue)] {
            for (i, offsets) in groups.enumerated() {
                let angle = rotation - CGFloat(2*i + (isRed == hex ? 0 : 1)) * .pi/12
                let dx = cos(angle), dy = sin(angle)
                for q in offsets {
                    let origin = CGPoint(x: center.x + q*dy, y: center.y - q*dx)
                    clip(origin, dx, dy, outline, isRed, into: &result)
                }
            }
        }
        return result
    }

    /// Half-open crossings also handle reflex corners and a line passing
    /// through a vertex. Pairing them clips each visible interval separately.
    private static func clip(_ p: CGPoint, _ dx: CGFloat, _ dy: CGFloat,
                             _ outline: [CGPoint], _ red: Bool, into result: inout [BoyleLine]) {
        var ts = [CGFloat]()
        var a = outline.last!
        for b in outline {
            let s = dx*(a.y-p.y) - dy*(a.x-p.x)
            let t = dx*(b.y-p.y) - dy*(b.x-p.x)
            if (s > 0) != (t > 0) {
                let f = s/(s-t)
                ts.append((a.x-p.x + (b.x-a.x)*f)*dx + (a.y-p.y + (b.y-a.y)*f)*dy)
            }
            a = b
        }
        ts.sort()
        func at(_ t: CGFloat) -> CGPoint { CGPoint(x: p.x + dx*t, y: p.y + dy*t) }
        for i in stride(from: 1, to: ts.count, by: 2) where ts[i]-ts[i-1] > 1e-7 {
            result.append(BoyleLine(a: at(ts[i-1]), b: at(ts[i]), isRed: red))
        }
    }
}
