#if DEBUG
import AppKit
import PenroseCore

/// Additional deterministic checks for 'swift run Penrose --check-ui --stress'.
/// All workspaces, figures, preferences and counters stay in memory.
@MainActor enum FeatureStress {
    static func run() throws {
        let preferences = Preferences(restore: false)
        let controls = ControlAction.allCases
        var swaps = 0
        for (i, left) in controls.enumerated() {
            for right in controls.dropFirst(i+1) where left.isMenu == right.isMenu {
                let map = [left.rawValue: right.defaultKey, right.rawValue: left.defaultKey]
                preferences.controls = Controls(overrides: map)
                let restored = Preferences(snapshot: preferences.snapshot)
                precondition(restored.controls.overrides == map, "Lost shortcut swap \(left) and \(right)")
                precondition(Controls(overrides: [left.rawValue: right.defaultKey]).isDefault)
                swaps += 1
            }
        }
        print("Stress passed · \(swaps) shortcut swaps and duplicate checks")

        let studio = Studio(restore: false)
        let canvas = TableView(studio)
        canvas.setFrameSize(NSSize(width: 400, height: 320))
        let lifetime = LifetimeStatistics(defaults: nil)
        var poses = 0, cases = 0, exports = 0, frames = 0
        for family in Family.allCases {
            studio.switchTo(family)
            var gallery = [Tile]()
            for kind in family.kinds {
                for hand in kind.canMirror ? [false, true] : [false] {
                    for turn in 0..<kind.orientationCount {
                        let i = gallery.count
                        let v = Vertex(6*(i%12), 0, 6*(i/12), 0, order: family.order)
                        let tile = Tile(kind, at: v, turn: turn, mirrored: hand)
                        gallery.append(tile)
                        precondition(Patch([tile]).check(tile) == .blocked, "Duplicate \(kind)")
                        for _ in 0..<100 { lifetime.record(kind) }
                    }
                }
            }
            poses += gallery.count
            if family.hasA1Markings {
                for tile in gallery { checkBrush(tile) }
            }
            let galleryStats = PatchStatistics(gallery, patch: Patch(gallery))
            precondition(galleryStats.holes == 0 && galleryStats.exposedEdges == gallery.flatMap(\.edges).count)
            precondition(lifetime.count(in: family) == gallery.count * 100)
            let examples = Example.choices(family).map { AmmannGrid.preservingFit($0.tiles(family)) }
            for tiles in examples + [gallery] {
                studio.edit(tiles, fit: true)
                canvas.fit()
                let before = studio.document
                let report = PatchStatistics(tiles, patch: studio.patch)
                let offset = Vertex(1 << 36, -200, 135, 29, order: family.order)
                let moved = tiles.reversed().map { $0.translated(by: offset) }
                var copy = before
                copy.tiles = moved
                let reopened = try Workspace.read(JSONEncoder().encode(copy))
                precondition(reopened == copy && reopened.tiles == moved)
                let after = PatchStatistics(moved, patch: Patch(moved))
                precondition(report.counts == after.counts && report.area == after.area &&
                             report.exposedEdges == after.exposedEdges && report.holes == after.holes &&
                             report.edgeDefects == after.edgeDefects && report.vertexDefects == after.vertexDefects,
                             "Statistics changed under translation or reordering of \(family)")
                precondition(report.counts.values.reduce(0, +) == tiles.count && report.area > 0)
                let revision = studio.boardRevision
                let projected = family == .octagonal || family == .socolar
                let modes = family.isBoyle ? 4 : (projected ? 3 : 2)
                for mode in 0..<modes {
                    for marks in [false, true] {
                        try autoreleasepool {
                            studio.set(\.marks, marks)
                            studio.set(\.bars, mode != 0)
                            if family.isBoyle {
                                studio.set(\.redBars, mode & 1 != 0)
                                studio.set(\.blueBars, mode & 2 != 0)
                            } else if projected {
                                studio.set(\.refined, mode != 2)
                            }
                            let doc = studio.document
                            let style = studio.preferences.style
                            try figures(doc, style: style)
                            exports += 2
                            for density: CGFloat in [1, 2] {
                                let pixels = raster(canvas, density: density)
                                precondition(raster(canvas, density: density) == pixels &&
                                             raster(canvas, density: density) == pixels,
                                             "Cache changed pixels on \(family), mode \(mode), marks \(marks), scale \(density)")
                                frames += 3
                            }
                            precondition(studio.boardRevision == revision && studio.tiles == tiles &&
                                         studio.document == doc, "Display changed \(family)")
                        }
                    }
                }
                cases += 1
            }
        }
        precondition(lifetime.total == poses * 100 && lifetime.discovered == Kind.allCases.count)
        lifetime.enabled = false
        for _ in 0..<1_000 { lifetime.record(.thick, mismatch: true) }
        precondition(lifetime.total == poses * 100 && !lifetime.earned.contains(.thisIsFine))
        print("Stress passed · \(poses) tile poses · \(cases) boards · \(exports) vector figures · \(frames) frames · \(lifetime.total) lifetime events")
    }

    // A cached Defect menu must never supply the next Strict hover.
    // Check the entire Strict menu, including multiple motifs of one pose.
    private static func checkBrush(_ tile: Tile) {
        let patch = Patch([tile]), cache = PreviewFitCache()
        for edge in patch.boundary {
            let point = (edge.a.point + edge.b.point) * 0.5
            func choices(_ strict: Bool) -> [Tile] {
                Preview(point: point, scale: 100, patch: patch, kind: tile.kind, turn: tile.turn,
                        strict: strict, dragging: false, free: false, fitCache: cache).choices
            }
            let fits = choices(true)
            let expected = tile.kind.family.kinds.flatMap { patch.placements(on: edge, kind: $0, strict: true) }
            precondition(fits.count == expected.count && Set(fits) == Set(expected))
            precondition(fits.allSatisfy { patch.check($0) == .legal })
            precondition(choices(false).allSatisfy { patch.check($0) != .blocked })
            precondition(choices(true) == fits)
        }
    }

    private static func raster(_ canvas: TableView, density: CGFloat) -> Data {
        let rect = canvas.bounds
        let c = CGContext(data: nil, width: Int(rect.width * density), height: Int(rect.height * density),
                          bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.scaleBy(x: density, y: density)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        canvas.draw(rect)
        return Data(bytes: c.data!, count: c.bytesPerRow * c.height)
    }

    private static func figures(_ doc: Workspace, style: TileStyle) throws {
        func export(_ format: FigureExporter.Format) throws -> Data {
            try FigureExporter.data(doc.tiles, format: format, marks: doc.marks, bars: doc.bars,
                                    style: style, refined: doc.refined,
                                    redBars: doc.redBars, blueBars: doc.blueBars)
        }
        let pdf = try export(.pdf)
        let page = CGDataProvider(data: pdf as CFData).flatMap { CGPDFDocument($0) }
        precondition(page?.numberOfPages == 1 && page?.page(at: 1)?.getBoxRect(.mediaBox).isEmpty == false)
        precondition(pdf.range(of: Data("/Subtype /Image".utf8)) == nil)
        let xml = try XMLDocument(data: export(.svg))
        let paths = xml.rootElement()?.elements(forName: "path") ?? []
        let ids = Set(paths.compactMap { $0.attribute(forName: "id")?.stringValue })
        precondition(ids.count == paths.count && ids.contains("outlines"))
        let layers = ids.filter { $0.hasPrefix("ammann-") || $0.hasPrefix("direction-") }
        // The legacy octagonal overlay starts on square diagonals.
        // An all-rhomb wheel must have no strokes in this mode.
        let seeded = doc.family != .octagonal || doc.refined || doc.tiles.contains { $0.kind == .octSquare }
        precondition(!layers.isEmpty == (doc.bars && seeded), "Line layer mismatch on \(doc.family), A1 \(doc.refined), bars \(doc.bars)")
        if doc.family.isBoyle {
            precondition(ids.contains("ammann-red") == doc.redBars && ids.contains("ammann-blue") == doc.blueBars)
        }
        if doc.family == .octagonal || doc.family == .socolar {
            precondition(ids.contains("vertex-arrows") == doc.marks)
        }
        if doc.needsProjection && doc.refined && doc.bars {
            let expected = AmmannGrid(placed: doc.tiles).segments.reduce(0) { $0 + $1.count }
            let strokes = paths.filter { layers.contains($0.attribute(forName: "id")!.stringValue!) }
                .reduce(0) { $0 + $1.attribute(forName: "d")!.stringValue!.filter { $0 == "L" }.count }
            precondition(strokes == expected, "An A1 segment disappeared from the SVG")
        }
    }
}
#endif
