import AppKit
import PenroseCore

/// Seasonal artwork shares the board's vector pipeline and its transparent
/// background. The design uses the same 166-point star radius as the icon.
enum CheerArt {
    private static let radius: CGFloat = 166
    private static let scale = (1 + sqrt(CGFloat(5))) / (2 * radius)

    static func layers(_ tiles: [Tile]) -> [TileArt.Layer] {
        guard tiles.contains(where: { $0.kind.family == .rhombs }) else { return [] }
        var result: [TileArt.Layer] = []
        func paint(_ kind: Kind, _ artwork: [TileArt.Layer], _ poses: [CGAffineTransform]) {
            let paths = artwork.map { _ in CGMutablePath() }
            for tile in tiles where tile.kind == kind {
                var transform = poses[tile.turn]
                let offset = tile.origin.point
                transform.tx += offset.x
                transform.ty += offset.y
                for i in artwork.indices {
                    paths[i].addPath(artwork[i].path, transform: transform)
                }
            }
            for (i, layer) in artwork.enumerated() where !paths[i].isEmpty {
                result.append(TileArt.Layer(id: layer.id, path: paths[i], color: layer.color,
                                            stroke: layer.stroke, join: .round))
            }
        }
        paint(.thick, tree, treePoses)
        paint(.thin, holly, hollyPoses)
        return result
    }

    // Map the icon's y-down frame into the y-up lattice. The star at the
    // top of each tree points to vertex 2, outward on the decagon.
    private static let treePoses = (0..<10).map { turn -> CGAffineTransform in
        let tip = Tile(.thick, turn: turn).vertices[2].point
        let x = tip.x / radius, y = tip.y / radius
        return CGAffineTransform(a: y, b: -x, c: -x, d: -y, tx: 0, ty: 0)
    }

    private static let hollyPoses = (0..<10).map { turn -> CGAffineTransform in
        let p = Tile(.thin, turn: turn).vertices
        let a = p[1].point, b = p[3].point
        let diagonal = 2 * radius * sin(CGFloat.pi / 5)
        let x = (b.x - a.x) / diagonal, y = (b.y - a.y) / diagonal
        return CGAffineTransform(a: x, b: y, c: y, d: -x,
                                 tx: (a.x + b.x) / 2, ty: (a.y + b.y) / 2)
    }

    private static func layer(_ id: String, _ path: CGPath, _ rgb: Int,
                              stroke: CGFloat? = nil) -> TileArt.Layer {
        let color = NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
                            green: CGFloat((rgb >> 8) & 255) / 255,
                            blue: CGFloat(rgb & 255) / 255, alpha: 1)
        return TileArt.Layer(id: "cheer-" + id, path: path, color: color,
                             stroke: stroke.map { $0 * scale }, join: .round)
    }

    private static func path(_ points: [(CGFloat, CGFloat)], closed: Bool = true) -> CGMutablePath {
        let path = CGMutablePath()
        path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { path.closeSubpath() }
        return path
    }

    private static func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> CGRect {
        CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
    }

    private static let tree: [TileArt.Layer] = {
        let trunk = CGPath(roundedRect: CGRect(x: -6, y: -67, width: 12, height: 38),
                           cornerWidth: 2, cornerHeight: 2, transform: nil)
        let pine = path([(0,-132), (-23,-96), (-13,-96), (-33,-78), (-20,-78), (-39,-59)], closed: false)
        pine.addQuadCurve(to: CGPoint(x: 39, y: -59), control: CGPoint(x: 0, y: -48))
        pine.addLine(to: CGPoint(x: 20, y: -78))
        pine.addLine(to: CGPoint(x: 33, y: -78))
        pine.addLine(to: CGPoint(x: 13, y: -96))
        pine.addLine(to: CGPoint(x: 23, y: -96))
        pine.closeSubpath()
        let light = path([(0,-129), (0,-54), (-37,-60), (-20,-78), (-32,-78), (-13,-96), (-22,-96)])
        let snow = path([(-16,-98), (-7,-100), (0,-97), (9,-100), (17,-98)], closed: false)
        snow.addPath(path([(-26,-79), (-12,-82), (0,-78), (13,-81), (25,-79)], closed: false))
        let star = path([(0,-146), (3,-139), (11,-138), (5,-133), (7,-125),
                         (0,-129), (-7,-125), (-5,-133), (-11,-138), (-3,-139)])
        let red = CGMutablePath()
        red.addEllipse(in: circle(-6, -108, 4))
        red.addEllipse(in: circle(8, -89, 4))
        red.addEllipse(in: circle(-15, -68, 4))
        let gold = CGPath(ellipseIn: circle(10, -64, 4.4), transform: nil)
        return [
            layer("trunk", trunk, 0x854729),
            layer("pine", pine, 0x075243),
            layer("pine-outline", pine, 0x043F38, stroke: 2.5),
            layer("pine-light", light, 0x117157),
            layer("snow", snow, 0xFFF8E2, stroke: 3.4),
            layer("star", star, 0xFFF5CC),
            layer("star-outline", star, 0xA56116, stroke: 1.5),
            layer("red", red, 0xF54339),
            layer("gold", gold, 0xFFD76B)
        ]
    }()

    private static let holly: [TileArt.Layer] = {
        let leaf = CGMutablePath()
        leaf.move(to: CGPoint(x: -1, y: 1))
        let curves: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (-15,-2,-18,-15), (-26,-7,-37,-10), (-39,-5,-57,-1),
            (-42,1,-38,7), (-25,6,-20,13), (-16,3,-1,1)
        ]
        for (cx, cy, x, y) in curves {
            leaf.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
        }
        leaf.closeSubpath()
        let pair = CGMutablePath()
        pair.addPath(leaf)
        pair.addPath(leaf, transform: CGAffineTransform(scaleX: -1, y: -1))
        let veins = path([(-3,0), (-39,-1)], closed: false)
        veins.addPath(path([(3,0), (39,1)], closed: false))
        var layers = [
            layer("leaves", pair, 0x086047),
            layer("leaf-outline", pair, 0x093F37, stroke: 2.5),
            layer("veins", veins, 0x9ADA75, stroke: 2.8)
        ]
        // Overlapping berries retain their individual outlines in paint order.
        let berries: [(CGFloat, CGFloat, CGFloat)] = [(1,7,7.5), (-6,-5,7.6), (8,-5,7.5)]
        let highlights = CGMutablePath()
        for (i, berry) in berries.enumerated() {
            let (x, y, r) = berry
            let fruit = CGPath(ellipseIn: circle(x, y, r), transform: nil)
            layers.append(layer("berry-\(i)", fruit, 0xD62429))
            layers.append(layer("berry-outline-\(i)", fruit, 0x8B1724, stroke: 1))
            highlights.addEllipse(in: circle(x - r * 0.24, y - r * 0.32, r * 0.23))
        }
        layers.append(layer("berry-lights", highlights, 0xFFF5D6))
        return layers
    }()
}
