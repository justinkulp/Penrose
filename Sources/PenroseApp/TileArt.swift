import AppKit
import PenroseCore

extension Kind {
    var paletteIndex: Int {
        switch self {
        case .thick, .kite, .octSquare, .dodecSquare, .triSquare: return 0
        case .hexagon: return 2
        default: return 1
        }
    }
}

/// Store opaque colours as sRGB bytes, independent of the display profile.
struct TileStyle: Equatable, Codable {
    static let standardWidth: CGFloat = 1.45
    var outlineWidth = standardWidth
    var monochromeBars = false
    private static let defaults = [0xF9B85B, 0x52B6B0, 0xAD95DA]
    private static let pale = [0xFDE6C4, 0xC1E5DF, 0xE2D9F2]
    private var large = defaults[0]
    private var small = defaults[1]
    // Absence of the third swatch is valid in earlier preferences.
    private var third: Int?

    private func swatch(_ index: Int) -> Int {
        switch index {
        case 0: return large
        case 1: return small
        default: return third ?? Self.defaults[2]
        }
    }

    func color(_ kind: Kind) -> NSColor {
        TileArt.rgb(swatch(kind.paletteIndex))
    }

    mutating func setColor(_ value: NSColor, for kind: Kind) {
        guard let c = value.usingColorSpace(.sRGB) else { return }
        func byte(_ component: CGFloat) -> Int {
            Int((max(0, min(1, component)) * 255).rounded())
        }
        let rgb = (byte(c.redComponent) << 16) | (byte(c.greenComponent) << 8) | byte(c.blueComponent)
        switch kind.paletteIndex {
        case 0: large = rgb
        case 1: small = rgb
        default: third = rgb == Self.defaults[2] ? nil : rgb
        }
    }

    fileprivate func fillColor(_ index: Int, bars: Bool) -> NSColor {
        let base = TileArt.rgb(swatch(index))
        guard bars else { return base }
        // Retain the original pale palette and give custom fills the same
        // contrast treatment so all five line families remain legible.
        if swatch(index) == Self.defaults[index] { return TileArt.rgb(Self.pale[index]) }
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

    private static let ink = rgb(0x203847)
    private static let paper = rgb(0xF9F8F4)
    private static let lineColors = [0x155BB0, 0xA9420E, 0x006B5C, 0xA01A52, 0x653BA4, 0x846307].map(rgb)
    private static let phi = (1 + CGFloat(5).squareRoot()) / 2

    /// One named compound path per paint operation. The board and both
    /// vector formats consume the very same curves and line widths.
    struct Layer {
        let id: String
        let path: CGPath
        let color: NSColor
        var stroke: CGFloat? = nil
        var join: CGLineJoin = .miter

        func paint(in context: CGContext) {
            context.addPath(path)
            if let stroke {
                context.setLineWidth(stroke)
                context.setLineJoin(join)
                context.setLineCap(.round)
                context.setStrokeColor(color.cgColor)
                context.strokePath()
            } else {
                context.setFillColor(color.cgColor)
                context.fillPath()
            }
        }
    }

    static func draw(_ tiles: [Tile], in context: CGContext, scale: CGFloat,
                     marks: Bool, bars: Bool, fill: Bool = true,
                     style: TileStyle = TileStyle(), refined: Bool = true,
                     grid: [[AmmannGrid.Segment]]? = nil) {
        context.saveGState()
        defer { context.restoreGState() }
        for layer in layers(tiles, scale: scale, marks: marks, bars: bars, fill: fill,
                            style: style, refined: refined, grid: grid) {
            layer.paint(in: context)
        }
    }

    static func layers(_ tiles: [Tile], scale: CGFloat, marks: Bool, bars: Bool,
                       fill: Bool = true, style: TileStyle, defects: Patch? = nil,
                       refined: Bool = true, grid: [[AmmannGrid.Segment]]? = nil) -> [Layer] {
        guard scale > 0, let family = tiles.first?.kind.family else { return [] }
        let useA1 = refined && (family == .socolar || family == .octagonal)
        let directions = family.order == 12 && !useA1
        var coverage = [Vertex: Int]()
        let fills = (0..<3).map { _ in CGMutablePath() }
        let outline = CGMutablePath()
        let lines = lineColors.map { _ in CGMutablePath() }
        let arrows = CGMutablePath(), dots = CGMutablePath(), rings = CGMutablePath()
        let radius = min(4.1 / scale, 0.052)
        let width = min(TileStyle.standardWidth / scale, 0.024)

        for tile in tiles {
            let polygon = CGMutablePath()
            polygon.addLines(between: tile.vertices.map(\.point))
            polygon.closeSubpath()
            if fill { fills[tile.kind.paletteIndex].addPath(polygon) }
            outline.addPath(polygon)
            guard marks || bars else { continue }

            let edges = tile.edges
            if !family.isPenrose {
                for (i, edge) in edges.enumerated() {
                    if marks {
                        let d = edges[i == 0 ? edges.count - 1 : i - 1].reversed.direction
                        coverage[edge.a, default: 0] += (d - edge.direction + family.order) % family.order
                    }
                    if bars && directions {
                        let path = lines[edge.direction % 6]
                        path.move(to: edge.a.point)
                        path.addLine(to: edge.b.point)
                    }
                }
                continue
            }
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

        if bars && useA1 {
            let segments = grid ?? AmmannGrid(tiles).segments
            for group in segments.prefix(tiles.count) {
                for segment in group {
                    let path = lines[segment.normal]
                    path.move(to: segment.a)
                    path.addLine(to: segment.b)
                }
            }
        } else if family == .octagonal && bars {
            octagonalLines(tiles, lines)
        }
        for (v, angle) in coverage {
            dots.addEllipse(in: circle(v.point, radius))
            if angle < family.order { rings.addEllipse(in: circle(v.point, radius * 0.58)) }
        }

        // Each layer is painted once across the whole patch. This avoids darker
        // shared edges and lets the transverse dart bar bridge the notch.
        var layers = [Layer]()
        if fill {
            for i in fills.indices where !fills[i].isEmpty {
                layers.append(Layer(id: "tiles-\(i)", path: fills[i], color: style.fillColor(i, bars: bars)))
            }
        }
        layers.append(Layer(id: "outlines", path: outline, color: ink,
                            stroke: width * style.outlineWidth / TileStyle.standardWidth))
        if bars {
            for i in lines.indices where !lines[i].isEmpty {
                layers.append(Layer(id: directions ? "direction-\(i)" : "ammann-\(i)", path: lines[i],
                                    color: style.monochromeBars ? .black : lineColors[i],
                                    stroke: width * (useA1 ? 0.88 : 1.15)))
            }
        }
        if !arrows.isEmpty {
            layers.append(Layer(id: "arrows", path: arrows, color: ink, stroke: width * 1.2, join: .round))
        }
        if !dots.isEmpty { layers.append(Layer(id: "vertices", path: dots, color: ink)) }
        if !rings.isEmpty { layers.append(Layer(id: "rings", path: rings, color: paper)) }
        if let defects {
            let red = NSColor(srgbRed: 0.84, green: 0.17, blue: 0.20, alpha: 1)
            if !defects.mismatchedEdges.isEmpty {
                let path = CGMutablePath()
                for edge in defects.mismatchedEdges {
                    path.move(to: edge.a.point)
                    path.addLine(to: edge.b.point)
                }
                layers.append(Layer(id: "defect-edges", path: path, color: red, stroke: 3.8 / scale))
            }
            if !defects.mismatchedVertices.isEmpty {
                let path = CGMutablePath()
                for vertex in defects.mismatchedVertices {
                    path.addEllipse(in: circle(vertex.point, 5 / scale))
                }
                layers.append(Layer(id: "defect-vertices", path: path, color: red))
            }
        }
        return layers
    }

    // Seed both diagonals of each square and continue along consecutive
    // collinear edges in either direction, stopping at gaps in the patch.
    private static func octagonalLines(_ tiles: [Tile], _ paths: [CGMutablePath]) {
        var next = [[Vertex: Vertex]](repeating: [:], count: 8)
        for tile in tiles {
            for e in tile.edges {
                next[e.direction][e.a] = e.b
                next[e.reversed.direction][e.b] = e.a
            }
        }
        func extend(_ start: Vertex, _ direction: Int) -> Vertex {
            var tip = start
            while let point = next[direction].removeValue(forKey: tip) {
                next[(direction + 4) % 8].removeValue(forKey: point)
                tip = point
            }
            return tip
        }
        for tile in tiles where tile.kind == .octSquare {
            let v = tile.vertices
            for index in 0..<2 {
                let d = (tile.turn + 1 + 2 * index) % 8
                let path = paths[d % 4]
                path.move(to: extend(v[index], (d + 4) % 8).point)
                path.addLine(to: extend(v[index + 2], d).point)
            }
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
        for kind in Kind.allCases where kind.family == .rhombs || kind.family == .kites {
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
