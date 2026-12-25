import AppKit
import PenroseCore

extension Family {
    // One swatch per unoriented line axis, or one per Boyle pattern.
    var lineColorCount: Int { isBoyle ? 2 : order / 2 }
}

extension Kind {
    var paletteIndex: Int {
        switch self {
        case .thick, .kite, .octSquare, .dodecSquare, .triSquare: return 0
        case .hexagon: return 2
        case .c4Square, .f4Square: return 0
        case .c4Rhomb, .f4Hexagon: return 3
        case .c4Octagon, .f4Dodecagon: return 4
        case .f4TriangleA: return 5
        case .f4TriangleB: return 6
        default: return 1
        }
    }
}

/// Store opaque colours as sRGB bytes, independent of the display profile.
struct TileStyle: Equatable, Codable {
    static let standardWidth: CGFloat = 1.45
    var outlineWidth = standardWidth
    private static let defaults = [0xF9B85B, 0x52B6B0, 0xAD95DA, 0x65CBEA, 0xF07793, 0x5869AD, 0xA676C6]
    private static let pale = [0xFDE6C4, 0xC1E5DF, 0xE2D9F2, 0xB5E6F8, 0xFAC1CF, 0xA5B1E1, 0xD0AEED]
    private var large = defaults[0]
    private var small = defaults[1]
    // Absence of the third swatch is valid in earlier preferences.
    private var third: Int?

    // The earlier shared swatches remain the fallback until a specific
    // species is edited. Store stable kind names so new families can be added.
    private var species: [String: Int]?

    private func inherited(_ index: Int) -> Int {
        switch index {
        case 0: return large
        case 1: return small
        case 2: return third ?? Self.defaults[2]
        default: return Self.defaults[index]
        }
    }

    private func swatch(_ kind: Kind) -> Int {
        species?[kind.rawValue] ?? inherited(kind.paletteIndex)
    }

    func color(_ kind: Kind) -> NSColor { TileArt.rgb(swatch(kind)) }

    func hasCustomColor(_ kind: Kind) -> Bool {
        swatch(kind) != Self.defaults[kind.paletteIndex]
    }

    mutating func resetColor(for kind: Kind) {
        setSwatch(Self.defaults[kind.paletteIndex], for: kind)
    }

    private mutating func setSwatch(_ rgb: Int, for kind: Kind) {
        if rgb == inherited(kind.paletteIndex) {
            species?[kind.rawValue] = nil
            if species?.isEmpty == true { species = nil }
        } else {
            if species == nil { species = [:] }
            species?[kind.rawValue] = rgb
        }
    }

    private struct LinePalette: Codable, Equatable {
        private static let axes = [0x155BB0, 0xA9420E, 0x006B5C, 0xA01A52, 0x653BA4, 0x846307]
        var colors: [Int]
        var monochrome = false

        init(_ family: Family) {
            colors = family.isBoyle ? [0xCF1732, 0x164FAB] : Array(Self.axes.prefix(family.lineColorCount))
        }
    }

    // Keep the shared keys from older preferences as read-only fallbacks.
    // A reset can override them without touching any other family.
    private var monochromeBars = false
    private var patternRed: Int?
    private var patternBlue: Int?
    private var linePalettes: [String: LinePalette]?

    private func inheritedLines(_ family: Family) -> LinePalette {
        var palette = LinePalette(family)
        palette.monochrome = monochromeBars
        if family.isBoyle {
            if let patternRed { palette.colors[0] = patternRed }
            if let patternBlue { palette.colors[1] = patternBlue }
        }
        return palette
    }

    private func lines(_ family: Family) -> LinePalette {
        guard let palette = linePalettes?[family.rawValue],
              palette.colors.count == family.lineColorCount else { return inheritedLines(family) }
        return palette
    }

    private mutating func storeLines(_ palette: LinePalette, for family: Family) {
        if palette == inheritedLines(family) {
            linePalettes?[family.rawValue] = nil
            if linePalettes?.isEmpty == true { linePalettes = nil }
        } else {
            if linePalettes == nil { linePalettes = [:] }
            linePalettes?[family.rawValue] = palette
        }
    }

    func lineColor(_ index: Int, for family: Family) -> NSColor {
        TileArt.rgb(lines(family).colors[index])
    }

    mutating func setLineColor(_ color: NSColor, at index: Int, for family: Family) {
        guard let rgb = Self.packed(color) else { return }
        var palette = lines(family)
        palette.colors[index] = rgb
        storeLines(palette, for: family)
    }

    func isMonochrome(_ family: Family) -> Bool { lines(family).monochrome }

    mutating func setMonochrome(_ enabled: Bool, for family: Family) {
        var palette = lines(family)
        palette.monochrome = enabled
        storeLines(palette, for: family)
    }

    func hasCustomLines(_ family: Family) -> Bool {
        lines(family) != LinePalette(family)
    }

    mutating func resetLines(for family: Family) {
        storeLines(LinePalette(family), for: family)
    }

    private static func packed(_ value: NSColor) -> Int? {
        guard let c = value.usingColorSpace(.sRGB) else { return nil }
        func byte(_ component: CGFloat) -> Int {
            Int((max(0, min(1, component)) * 255).rounded())
        }
        return (byte(c.redComponent) << 16) | (byte(c.greenComponent) << 8) | byte(c.blueComponent)
    }

    mutating func setColor(_ value: NSColor, for kind: Kind) {
        guard let rgb = Self.packed(value) else { return }
        setSwatch(rgb, for: kind)
    }

    fileprivate func fillColor(_ kind: Kind, bars: Bool) -> NSColor {
        let index = kind.paletteIndex
        let base = color(kind)
        guard bars else { return base }
        // Retain the original pale palette and give custom fills the same
        // contrast treatment so all five line families remain legible.
        if !hasCustomColor(kind) { return TileArt.rgb(Self.pale[index]) }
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

    static let ink = rgb(0x203847)
    private static let paper = rgb(0xF9F8F4)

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
                     grid: [AmmannGrid.Decoration]? = nil,
                     redBars: Bool = true, blueBars: Bool = true, cheer: Bool = false) {
        context.saveGState()
        defer { context.restoreGState() }
        for layer in layers(tiles, scale: scale, marks: marks, bars: bars, fill: fill,
                            style: style, refined: refined, grid: grid,
                            redBars: redBars, blueBars: blueBars, cheer: cheer) {
            layer.paint(in: context)
        }
    }

    static func layers(_ tiles: [Tile], scale: CGFloat, marks: Bool, bars: Bool,
                       fill: Bool = true, style: TileStyle, defects: Patch? = nil,
                       refined: Bool = true, grid: [AmmannGrid.Decoration]? = nil,
                       redBars: Bool = true, blueBars: Bool = true, cheer: Bool = false) -> [Layer] {
        guard scale > 0, let family = tiles.first?.kind.family else { return [] }
        let projected = family == .socolar || family == .octagonal
        let useA1 = refined && projected
        let fit = projected && (marks || (bars && useA1)) ? grid ?? AmmannGrid(placed: tiles).decorations : []
        let directions = family.order == 12 && !useA1 && !family.isBoyle
        var coverage = [Vertex: Int]()
        let fills = (0..<(family.isBoyle ? 7 : 3)).map { _ in CGMutablePath() }
        let outline = CGMutablePath()
        let lines = (0..<family.lineColorCount).map { _ in CGMutablePath() }
        let arrows = CGMutablePath(), dots = CGMutablePath(), rings = CGMutablePath()
        let keys = CGMutablePath()
        var arrowPaths = [BoyleArrow.Ink: CGMutablePath]()
        let radius = min(4.1 / scale, 0.052)
        let width = min(TileStyle.standardWidth / scale, 0.024)

        for (index, tile) in tiles.enumerated() {
            let polygon = CGMutablePath()
            polygon.addLines(between: tile.vertices.map(\.point))
            polygon.closeSubpath()
            if fill { fills[tile.kind.paletteIndex].addPath(polygon) }
            outline.addPath(polygon)
            guard marks || bars else { continue }

            if family.isBoyle && bars {
                for segment in tile.boyleLines where segment.isRed ? redBars : blueBars {
                    let path = lines[segment.isRed ? 0 : 1]
                    path.move(to: segment.a)
                    path.addLine(to: segment.b)
                }
            }
            if family.isBoyle {
                guard marks else { continue }
                for (edge, symbol) in zip(tile.edges, tile.boyleArrows) {
                    if arrowPaths[symbol.ink] == nil { arrowPaths[symbol.ink] = CGMutablePath() }
                    let path = arrowPaths[symbol.ink]!
                    let a = edge.a.point, b = edge.b.point
                    // On F4 a colored chord can carry a color alone. Its
                    // whole length matters even when there is no chevron.
                    if symbol.ink != .black {
                        path.move(to: a)
                        path.addLine(to: b)
                    }
                    if symbol.tag != 0 {
                        let length = hypot(b.x - a.x, b.y - a.y)
                        let size = min(3.6 / scale, 0.034, length * 0.22)
                        addArrow(edge, to: path, size: size / length, bars: false, tag: symbol.tag)
                    }
                }
                continue
            }
            let edges = tile.edges
            if !family.isPenrose {
                for (i, edge) in edges.enumerated() {
                    if marks {
                        let end = edges[i == 0 ? edges.count - 1 : i - 1].reversed.direction
                        if fit.indices.contains(index), fit[index].arrows.indices.contains(i) {
                            let symbol = fit[index].arrows[i]
                            // Socolar's printed arrows point inward in internal space.
                            let sign = family == .socolar ? -symbol.edgeSign : symbol.edgeSign
                            addArrow(edge, to: arrows, size: radius, bars: bars && useA1, tag: sign)
                            if let rotation = symbol.socolarKey {
                                addSocolarKey(rotation, at: edge, end: end, to: keys, size: min(15 / scale, 0.15))
                            } else {
                                addKey(symbol, at: edge, end: end, to: keys, size: min(10 / scale, 0.12))
                            }
                        } else {
                            // Keep star indicators for Stampfli and unresolved components.
                            coverage[edge.a, default: 0] += (end - edge.direction + edge.directionOrder) % edge.directionOrder
                        }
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
            for group in fit.prefix(tiles.count) {
                for segment in group.segments {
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
            for kind in family.kinds {
                let i = kind.paletteIndex
                guard !fills[i].isEmpty else { continue }
                layers.append(Layer(id: "tiles-\(i)", path: fills[i], color: style.fillColor(kind, bars: bars)))
            }
        }
        if cheer && fill && family == .rhombs {
            layers += CheerArt.layers(tiles)
            if bars {
                layers.append(Layer(id: "cheer-wash", path: outline, color: paper.withAlphaComponent(0.66)))
            }
        }
        // At some zoom levels Quartz fills a whole 45° sector at an
        // eight-way miter. A round join leaves all eight interiors clear.
        layers.append(Layer(id: "outlines", path: outline, color: ink,
                            stroke: width * style.outlineWidth / TileStyle.standardWidth,
                            join: family == .octagonal ? .round : .miter))
        if bars {
            let monochrome = style.isMonochrome(family)
            for i in lines.indices where !lines[i].isEmpty {
                let id = family.isBoyle ? (i == 0 ? "ammann-red" : "ammann-blue") :
                    (directions ? "direction-\(i)" : "ammann-\(i)")
                layers.append(Layer(id: id, path: lines[i],
                                    color: monochrome ? .black : style.lineColor(i, for: family),
                                    stroke: width * (useA1 || family.isBoyle ? 0.88 : 1.15)))
            }
        }
        for symbol in [BoyleArrow.Ink.black, .cyan, .purple, .red] {
            guard let path = arrowPaths[symbol] else { continue }
            let color: NSColor
            switch symbol {
            case .black: color = ink
            case .cyan: color = rgb(0x0083A9)
            case .red: color = rgb(0xCF1732)
            case .purple: color = rgb(0x773591)
            }
            layers.append(Layer(id: "arrow-\(symbol)", path: path, color: color,
                                stroke: min((symbol == .black ? 1.55 : 2.25) / scale, 0.022), join: .round))
        }
        if !arrows.isEmpty {
            layers.append(Layer(id: "arrows", path: arrows, color: ink, stroke: width * 1.2, join: .round))
        }
        if !keys.isEmpty { layers.append(Layer(id: "vertex-arrows", path: keys, color: ink)) }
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

    // Ammann's key (Lê, Local Rules, Fig. 2). Adjacent pieces contribute
    // their own wedges, so a boundary shows only the surviving fragments.
    private static let keyOutline: [CGPoint] = {
        let h = sqrt(CGFloat(2))
        return [CGPoint(x: -1, y: -1), CGPoint(x: 0, y: -1), CGPoint(x: 0, y: -h),
                CGPoint(x: h, y: 0), CGPoint(x: 0, y: h), CGPoint(x: 0, y: 1), CGPoint(x: -1, y: 1)]
    }()

    private static func addKey(_ symbol: OriginalArrow, at edge: Edge, end: Int,
                               to path: CGMutablePath, size: CGFloat) {
        let n = edge.directionOrder
        let angle = CGFloat(symbol.vertexDirection) * .pi / CGFloat(n)
        let turn = CGAffineTransform(rotationAngle: angle)
        var ring = keyOutline.map { $0.applying(turn) }
        // Clip in vertex-relative coordinates before translating to the board.
        for k in [edge.direction, end + n/2] {
            let u = Vertex.unit(k, order: n).point
            func side(_ p: CGPoint) -> CGFloat {
                let cross = u.x*p.y - u.y*p.x
                return abs(cross) < 1e-12 ? 0 : cross
            }
            guard var previous = ring.last else { return }
            var next = [CGPoint]()
            var a = side(previous)
            for p in ring {
                let b = side(p)
                if a*b < 0 { next.append(point(previous, p, a/(a-b))) }
                if b >= 0 { next.append(p) }
                previous = p
                a = b
            }
            ring = next
        }
        let center = edge.a.point
        path.addLines(between: ring.map { center + $0 * size })
        path.closeSubpath()
    }

    // Steurer & Deloudi, Fig. 1.20. Each 30° sector has two short radii
    // (0), or a long radius at the start (−1) or end (+1) of its CCW arc.
    // Draw only this tile's sectors, including the radial steps between them.
    private static let socolarSectors = [0,-1,0,1,0,1,0,1,0,-1,0,-1]

    private static func addSocolarKey(_ rotation: Int, at edge: Edge, end: Int,
                                      to path: CGMutablePath, size: CGFloat) {
        let center = edge.a.point, long = size * (1 + sqrt(CGFloat(3))) / 2
        let start = edge.direction, span = (end - start + 12) % 12
        path.move(to: center)
        var previous: CGFloat = 0
        for k in start..<(start + span) {
            let sector = socolarSectors[(k - rotation + 12) % 12]
            let a = sector < 0 ? long : size
            let b = sector > 0 ? long : size
            if a != previous { path.addLine(to: center + Vertex.unit(k, order: 12).point * a) }
            path.addLine(to: center + Vertex.unit(k+1, order: 12).point * b)
            previous = b
        }
        path.closeSubpath()
    }

    private static func addArrow(_ e: Edge, to path: CGMutablePath, size r: CGFloat, bars: Bool, tag: Int? = nil) {
        let sign = tag ?? e.tag
        let tail = (sign > 0 ? e.a : e.b).point
        let head = (sign > 0 ? e.b : e.a).point
        let count = abs(sign)
        // Avoid crossings at the midpoint. From the arrow's tail, the
        // Socolar A1 grid also intersects near 0.289, 0.384 and 0.711.
        let socolarBars = bars && e.directionOrder == 12
        let offset: CGFloat = socolarBars ? 0.65 : 0.68
        let center = point(tail, head, bars && count == 1 ? offset : 0.5)
        let size = socolarBars ? min(r, 0.04) : r
        let dx = (head.x - tail.x) * size, dy = (head.y - tail.y) * size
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

    private static func segments(_ edges: [Edge], family: Family) -> [Segment] {
        PenroseBars.segments(edges, family: family)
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
