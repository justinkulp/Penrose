#if DEBUG
import AppKit
import PenroseCore

/// Keep the migration fixtures independent of today's TileStyle encoder.
@MainActor func checkSpeciesColors() {
    struct OldStyle: Encodable {
        let outlineWidth = 2.25
        var monochromeBars = false
        let large = 0x123456
        let small = 0x345678
        let third: Int?
        let patternRed = 0xDE0033
        let patternBlue = 0x2200AB
    }

    let factory = TileStyle()
    let prefs = Preferences(restore: false)
    for third: Int? in [nil, 0x452389] {
        let old = OldStyle(third: third)
        let data = try! JSONEncoder().encode(old)
        prefs.style = try! JSONDecoder().decode(TileStyle.self, from: data)
        precondition(prefs.style.outlineWidth == old.outlineWidth)
        for kind in Kind.allCases {
            let expected: Int
            switch kind {
            case .thick, .kite, .octSquare, .dodecSquare, .triSquare, .c4Square, .f4Square:
                expected = old.large
            case .thin, .dart, .octRhomb, .dodecRhomb, .triangle:
                expected = old.small
            case .hexagon: expected = old.third ?? rgb(factory.color(kind))
            default: expected = rgb(factory.color(kind))
            }
            precondition(rgb(prefs.style.color(kind)) == expected, "Legacy fill for \(kind)")
        }
        prefs.style.resetColor(for: .thick)
        let reset = Preferences(snapshot: prefs.snapshot).style
        precondition(!reset.hasCustomColor(.thick) && reset.color(.thick) == factory.color(.thick))
        precondition(rgb(reset.color(.kite)) == old.large && rgb(reset.color(.f4Square)) == old.large)
    }

    var expected = [Kind: NSColor]()
    for (i, kind) in Kind.allCases.enumerated() {
        let color = NSColor(srgbRed: CGFloat(10*i + 1) / 255, green: 0, blue: 1, alpha: 1)
        expected[kind] = color
        prefs.style.setColor(color, for: kind)
    }
    let saved = Preferences(snapshot: prefs.snapshot).style
    precondition(saved == prefs.style)
    for family in [Family.boyleC4, .boyleF4] {
        precondition(rgb(saved.lineColor(0, for: family)) == 0xDE0033)
        precondition(rgb(saved.lineColor(1, for: family)) == 0x2200AB)
    }
    for kind in Kind.allCases {
        precondition(saved.hasCustomColor(kind) && rgb(saved.color(kind)) == rgb(expected[kind]!))
        var reset = saved
        reset.resetColor(for: kind)
        precondition(!reset.hasCustomColor(kind) && reset.color(kind) == factory.color(kind))
        for other in Kind.allCases where other != kind {
            precondition(reset.color(other) == saved.color(other), "Reset \(kind) changed \(other)")
        }
    }

    // Distinct fill paths matter even for pieces that shared a swatch in v1.
    for family in Family.allCases {
        let tiles = family.kinds.enumerated().map { i, kind in
            Tile(kind, at: Vertex(4*i, 0, 0, 0, order: family.order))
        }
        for bars in [false, true] {
            let layers = TileArt.layers(tiles, scale: 100, marks: false, bars: bars, style: saved)
            for tile in tiles {
                let fills = layers.filter { $0.stroke == nil && $0.path.contains(tile.center) }
                let raw = expected[tile.kind]!
                let color = bars ? raw.blended(withFraction: 0.64, of: .white)! : raw
                precondition(fills.count == 1 && rgb(fills[0].color) == rgb(color), "Paint \(tile.kind)")
            }
        }
    }
    print("✓ Independent species colors migrate, reset, reopen and render with and without lines")
    let old = OldStyle(monochromeBars: true, third: nil)
    let data = try! JSONEncoder().encode(old)
    checkLineColors(try! JSONDecoder().decode(TileStyle.self, from: data))
}

private func rgb(_ color: NSColor) -> Int {
    let c = color.usingColorSpace(.sRGB)!
    func byte(_ x: CGFloat) -> Int { Int((255 * x).rounded()) }
    return (byte(c.redComponent) << 16) | (byte(c.greenComponent) << 8) | byte(c.blueComponent)
}

/// Every family has its own palette, including the two views of each fitted grid.
@MainActor private func checkLineColors(_ legacy: TileStyle) {
    let counts: [Family: Int] = [.rhombs: 5, .kites: 5, .octagonal: 4, .socolar: 6,
                                 .squareTriangle: 6, .boyleC4: 2, .boyleF4: 2]
    let factory = TileStyle()
    let prefs = Preferences(restore: false)
    prefs.style = legacy
    var expected = [Family: [Int]]()
    func colors(_ style: TileStyle, _ family: Family) -> [Int] {
        (0..<family.lineColorCount).map { rgb(style.lineColor($0, for: family)) }
    }

    for family in [Family.boyleC4, .boyleF4] {
        precondition(colors(legacy, family) == [0xDE0033, 0x2200AB])
    }
    for (n, family) in Family.allCases.enumerated() {
        precondition(family.lineColorCount == counts[family])
        precondition(!factory.isMonochrome(family) && !factory.hasCustomLines(family))
        precondition(legacy.isMonochrome(family) && legacy.hasCustomLines(family))
        expected[family] = (0..<family.lineColorCount).map { i in
            let c = NSColor(srgbRed: CGFloat(n + 1)/10, green: CGFloat(i + 1)/10, blue: 1, alpha: 1)
            prefs.style.setLineColor(c, at: i, for: family)
            return rgb(c)
        }
    }
    let saved = Preferences(snapshot: prefs.snapshot).style
    for family in Family.allCases {
        precondition(saved.isMonochrome(family) && colors(saved, family) == expected[family])
        prefs.style = saved
        prefs.style.setMonochrome(false, for: family)
        let enabled = Preferences(snapshot: prefs.snapshot).style
        precondition(!enabled.isMonochrome(family) && enabled.hasCustomLines(family))
        precondition(colors(enabled, family) == expected[family])

        // Detached, rotated tiles exercise all directions even in edge mode.
        let tiles = (0..<family.lineColorCount).map { i in
            Tile(family.kinds[0], at: Vertex(4*i, 0, 0, 0, order: family.order), turn: i)
        }
        let fitted = family == .octagonal || family == .socolar
        for refined in fitted ? [true, false] : [true] {
            let edges = family == .squareTriangle || (family == .socolar && !refined)
            for style in [enabled, saved] {
                let layers = TileArt.layers(tiles, scale: 100, marks: false, bars: true,
                                            style: style, refined: refined)
                for (i, color) in expected[family]!.enumerated() {
                    let id = family.isBoyle ? (i == 0 ? "ammann-red" : "ammann-blue")
                        : (edges ? "direction-\(i)" : "ammann-\(i)")
                    let painted = layers.first { $0.id == id }.map { rgb($0.color) }
                    precondition(painted == (style.isMonochrome(family) ? 0 : color), "Paint \(family) \(id)")
                }
            }
        }
        prefs.style = saved
        prefs.style.resetLines(for: family)
        let reset = Preferences(snapshot: prefs.snapshot).style
        precondition(!reset.isMonochrome(family) && !reset.hasCustomLines(family))
        precondition(colors(reset, family) == colors(factory, family))
        precondition(reset.color(.kite) == legacy.color(.kite))
        prefs.style.setMonochrome(true, for: family)
        let mono = Preferences(snapshot: prefs.snapshot).style
        precondition(mono.isMonochrome(family) && mono.hasCustomLines(family))
        precondition(colors(mono, family) == colors(factory, family))
        for other in Family.allCases where other != family {
            precondition(enabled.isMonochrome(other) && reset.isMonochrome(other))
            precondition(colors(enabled, other) == expected[other] && colors(reset, other) == expected[other])
        }
    }
    print("✓ Family line colors and monochrome settings migrate, render and reset independently")
}
#endif
