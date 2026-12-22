import AppKit
import PenroseCore

/// Store opaque colours as sRGB bytes, independent of the display profile.
struct TileStyle: Equatable, Codable {
    static let standardWidth: CGFloat = 1.45
    var outlineWidth = standardWidth
    var monochromeBars = false
    private var large = 0xF9B85B
    private var small = 0x52B6B0

    func color(_ kind: Kind) -> NSColor {
        TileArt.rgb(kind == .thick || kind == .kite ? large : small)
    }

    mutating func setColor(_ value: NSColor, for kind: Kind) {
        guard let c = value.usingColorSpace(.sRGB) else { return }
        func byte(_ component: CGFloat) -> Int {
            Int((max(0, min(1, component)) * 255).rounded())
        }
        let rgb = (byte(c.redComponent) << 16) | (byte(c.greenComponent) << 8) | byte(c.blueComponent)
        if kind == .thick || kind == .kite { large = rgb } else { small = rgb }
    }

    fileprivate func fillColor(_ kind: Kind, bars: Bool) -> NSColor {
        let base = color(kind)
        guard bars else { return base }
        // Retain the original pale palette and give custom fills the same
        // contrast treatment so all five line families remain legible.
        if base == TileStyle().color(kind) {
            return TileArt.rgb(kind == .thick || kind == .kite ? 0xFDE6C4 : 0xC1E5DF)
        }
        return base.blended(withFraction: 0.64, of: .white) ?? base
    }
}

/// The context maps the mathematical plane (y up) to the viewport.
/// Distances on a tile are in edge units. Pen widths are in screen points.
enum TileArt {
    fileprivate static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    private static let ink = rgb(0x203847).cgColor
    private static let paper = rgb(0xF9F8F4).cgColor
    private static let lineColors = [0x155BB0, 0xA9420E, 0x006B5C, 0xA01A52, 0x653BA4].map(rgb)
    private static let phi = (1 + CGFloat(5).squareRoot()) / 2

    private static func index(_ kind: Kind) -> Int {
        (kind == .thick || kind == .kite) ? 0 : 1
    }

    static func color(_ kind: Kind) -> NSColor { TileStyle().color(kind) }

    static func draw(_ tiles: [Tile], in context: CGContext, scale: CGFloat,
                     marks: Bool, bars: Bool, fill: Bool = true,
                     style: TileStyle = TileStyle()) {
        guard scale > 0, !tiles.isEmpty else { return }
        context.saveGState()
        defer { context.restoreGState() }

        let fills = [CGMutablePath(), CGMutablePath()]
        let outline = CGMutablePath()
        let lines = lineColors.map { _ in CGMutablePath() }
        let arrows = CGMutablePath(), dots = CGMutablePath(), rings = CGMutablePath()
        let radius = min(4.1 / scale, 0.052)
        let width = min(TileStyle.standardWidth / scale, 0.024)

        for tile in tiles {
            let polygon = CGMutablePath()
            polygon.addLines(between: tile.vertices.map(\.point))
            polygon.closeSubpath()
            if fill { fills[index(tile.kind)].addPath(polygon) }
            outline.addPath(polygon)
            guard marks || bars else { continue }

            let edges = tile.edges
            if bars {
                for line in segments(edges, family: tile.kind.family) {
                    let path = lines[line.normal]
                    path.move(to: line.a)
                    path.addLine(to: line.b)
                }
            }
            if marks {
                for edge in edges {
                    if tile.kind.family == .rhombs {
                        addArrow(edge, to: arrows, size: radius, bars: bars)
                    } else {
                        // A positive edge goes from T (open) to H (solid).
                        let p = edge.a.point
                        dots.addEllipse(in: circle(p, radius))
                        if edge.tag > 0 { rings.addEllipse(in: circle(p, radius * 0.58)) }
                    }
                }
            }
        }

        // Each layer is painted once across the whole patch. This avoids darker
        // shared edges and lets the transverse dart bar bridge the notch.
        if fill {
            let palette = [Kind.thick, .thin].map { style.fillColor($0, bars: bars) }
            for i in fills.indices {
                context.setFillColor(palette[i].cgColor)
                context.addPath(fills[i])
                context.fillPath()
            }
        }

        context.setLineJoin(.miter)
        context.setLineCap(.round)
        context.setLineWidth(width * style.outlineWidth / TileStyle.standardWidth)
        context.setStrokeColor(ink)
        context.addPath(outline)
        context.strokePath()

        if bars {
            context.setLineWidth(width * 1.15)
            for i in lines.indices {
                context.setStrokeColor(style.monochromeBars ? NSColor.black.cgColor : lineColors[i].cgColor)
                context.addPath(lines[i])
                context.strokePath()
            }
        }

        if marks {
            context.setLineJoin(.round)
            context.setLineWidth(width * 1.2)
            context.setStrokeColor(ink)
            context.addPath(arrows)
            context.strokePath()
            context.setFillColor(ink)
            context.addPath(dots)
            context.fillPath()
            context.setFillColor(paper)
            context.addPath(rings)
            context.fillPath()
        }
    }

    private static func circle(_ p: CGPoint, _ r: CGFloat) -> CGRect {
        CGRect(x: p.x - r, y: p.y - r, width: 2*r, height: 2*r)
    }

    private static func point(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y))
    }

    private static func addArrow(_ e: Edge, to path: CGMutablePath, size r: CGFloat, bars: Bool) {
        let tail = (e.tag > 0 ? e.a : e.b).point
        let head = (e.tag > 0 ? e.b : e.a).point
        let count = abs(e.tag)
        // Move singles off the two intersecting Ammann lines at the midpoint.
        let center = point(tail, head, bars && count == 1 ? 0.68 : 0.5)
        let dx = (head.x - tail.x) * r, dy = (head.y - tail.y) * r
        func local(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + dx*x - dy*y, y: center.y + dy*x + dx*y)
        }
        for i in 0..<count {
            let x = (CGFloat(i) - CGFloat(count - 1) / 2) * 1.18
            path.move(to: local(x - 0.62, -1))
            path.addLine(to: local(x + 0.62, 0))
            path.addLine(to: local(x - 0.62, 1))
        }
    }

    private typealias Segment = (normal: Int, a: CGPoint, b: CGPoint)

    /// Each bar has two endpoints labelled by the same unoriented normal.
    /// Indices are in 36° increments modulo 5. Distances are fractions of
    /// the edge measured from the tail (P3) or T (P2).
    private static func segments(_ edges: [Edge], family: Family) -> [Segment] {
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
                    mark(0, 1 / (4 * phi))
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

    /// In all 40 poses, check every normal and reverse every shared-edge
    /// traversal. Reversal must preserve both the segment and its colour.
    static func validateBars() -> Bool {
        for kind in Kind.allCases {
            for turn in 0..<10 {
                let tile = Tile(kind, turn: turn)
                let lines = segments(tile.edges, family: kind.family)
                let reversed = segments(tile.edges.map(\.reversed), family: kind.family)
                let count = kind.family == .rhombs ? 5 : 3
                guard lines.count == count, Set(lines.map { $0.normal }).count == count,
                      reversed.count == count else { return false }
                for (line, other) in zip(lines, reversed) {
                    let n = Vertex.unit(line.normal).point
                    let dot = n.x * (line.a.x - line.b.x) + n.y * (line.a.y - line.b.y)
                    guard line.a != line.b, abs(dot) < 1e-10, line == other else { return false }
                }
            }
        }
        return true
    }
}
