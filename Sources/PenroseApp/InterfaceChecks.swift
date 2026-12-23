#if DEBUG
import AppKit
import PenroseCore

// Run in an isolated, non-restoring workspace with 'swift run Penrose --check-ui'.
// Exercise actual AppKit event handlers without posting global events or
// requiring Accessibility or Screen Recording permissions.
@MainActor func checkInterface(_ studio: Studio) {
    func require(_ result: Bool, _ name: String) {
        if !result { fputs("Failed: \(name)\n", stderr); exit(1) }
        print("✓ " + name)
    }
    guard let canvas = studio.canvas, let window = canvas.window,
          let view = window.contentView else { fputs("No window\n", stderr); exit(1) }
    func event(_ type: NSEvent.EventType, _ p: CGPoint, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: canvas.convert(p, to: nil),
                           modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                           clickCount: 1, pressure: 1)!
    }
    func click(_ p: CGPoint, _ flags: NSEvent.ModifierFlags = []) {
        canvas.mouseDown(with: event(.leftMouseDown, p, flags))
        canvas.mouseUp(with: event(.leftMouseUp, p, flags))
    }
    func drag(_ a: CGPoint, _ b: CGPoint) {
        canvas.mouseDown(with: event(.leftMouseDown, a))
        canvas.mouseDragged(with: event(.leftMouseDragged, b))
        canvas.mouseUp(with: event(.leftMouseUp, b))
    }
    func point(_ tile: Tile) -> CGPoint { canvas.viewPoint(tile.center) }
    require(canvas.bounds.width > 400 && canvas.bounds.height > 300, "Native window and canvas")
    require(TileArt.validateBars(), "Ammann bars in all forty orientations")
    if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let file = URL(fileURLWithPath: ".build/tabletop.png")
        try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }
    func snapshot(_ name: String) {
        // Give SwiftUI a chance to lay out the changed palette.
        RunLoop.main.run(until: Date().addingTimeInterval(0.27))
        if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let file = URL(fileURLWithPath: ".build/" + name + ".png")
            try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
        }
    }
    let openEdge = studio.patch.boundary.first { e in
        studio.family.kinds.allSatisfy { !studio.patch.placements(on: e, kind: $0, strict: true).isEmpty }
    }
    if let edge = openEdge {
        canvas.mouseMoved(with: event(.mouseMoved, canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)))
        if let bitmap = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds) {
            canvas.cacheDisplay(in: canvas.bounds, to: bitmap)
            let file = URL(fileURLWithPath: ".build/hover.png")
            try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
        }
    }
    for family in Family.allCases where family.isPenrose {
        studio.switchTo(family)
        for example in Example.choices(family) {
            studio.start(example)
            let tiles = studio.tiles
            let valid = tiles.indices.allSatisfy {
                var others = tiles
                let tile = others.remove(at: $0)
                return Patch(others).check(tile) == .legal
            }
            require(valid, "Legal " + example.rawValue)
        }
        studio.start(nil)
        let origin = canvas.viewPoint(.zero)
        click(origin)
        require(studio.tiles.count == 1, "Place a tile")
        let first = studio.tiles[0]
        require(first.origin == .zero && length(point(first) - origin) < 1, "First tile defines origin")
        let edge = first.edges[0]
        let mid = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
        canvas.mouseMoved(with: event(.mouseMoved, mid))
        require(canvas.preview?.choices.count == 2, "Two strict fits on first edge")
        let original = canvas.preview?.tile
        let originalScale = canvas.scale
        let originalCenter = canvas.world(mid)
        func scroll(_ dy: CGFloat, _ time: TimeInterval, precise: Bool = false,
                    phase: NSEvent.Phase = [], momentum: NSEvent.Phase = [],
                    flags: NSEvent.ModifierFlags = []) {
            canvas.scroll(at: mid, delta: CGPoint(x: 0, y: dy), precise: precise,
                          phase: phase, momentum: momentum, flags: flags, time: time)
        }
        studio.preferences.scrollToCycle = false
        scroll(-1, 0.1)
        require(canvas.scale < originalScale, "Disabled cycling preserves wheel zoom on an edge")
        canvas.zoom(by: originalScale / canvas.scale, around: mid)
        studio.preferences.scrollToCycle = true
        canvas.mouseMoved(with: event(.mouseMoved, mid))
        scroll(-3, 1)
        require(canvas.preview?.index == 1, "One wheel event chooses one alternative")
        scroll(1, 1.1)
        require(canvas.preview?.tile == original, "Reverse wheel selection")
        scroll(-2, 2, precise: true, phase: .began)
        require(canvas.preview?.tile == original, "Ignore initial trackpad jitter")
        scroll(-9, 2.02, precise: true, phase: .changed)
        scroll(-50, 2.03, precise: true, phase: .changed)
        scroll(0, 2.05, precise: true, phase: .ended)
        scroll(-100, 2.2, precise: true, momentum: .began)
        require(canvas.preview?.index == 1 && abs(canvas.scale - originalScale) < 1e-8 &&
                length(canvas.world(mid) - originalCenter) < 1e-8, "Trackpad cycles once, no drift from momentum")
        let chosen = canvas.preview?.tile
        click(mid)
        require(studio.tiles.count == 2 && studio.tiles.last == chosen, "Cycle and attach")
        let old = studio.tiles
        drag(point(first), point(studio.tiles[1]))
        require(studio.tiles == old, "Reject overlapping drag and restore original")
        studio.undo()
        require(studio.tiles.count == 1, "Undo")
        studio.redo()
        require(studio.tiles.count == 2, "Redo")
        studio.undo()
        studio.set(\.strict, false)
        canvas.mouseMoved(with: event(.mouseMoved, mid))
        let choices = canvas.preview?.choices ?? []
        let i = choices.firstIndex { studio.patch.check($0) == .mismatch }
        require(i != nil, "Defect alternatives")
        scroll(1, 3)
        require(canvas.preview?.index == choices.count - 1, "Reverse through defect fits")
        scroll(-1, 3.1)
        require(canvas.preview?.index == 0, "Wrap to first placement")
        for j in 0..<(i ?? 0) { scroll(-1, 4 + Double(j)) }
        click(mid)
        require(!studio.patch.mismatchedEdges.isEmpty, "Place a mismatched tile")
        studio.set(\.strict, true)
        studio.undo()
        require(studio.document.strict, "Undo preserves mode")
        let destination = origin + CGPoint(x: 185, y: 0)
        drag(point(first), destination)
        require(studio.tiles.count == 1 && length(point(studio.tiles[0]) - destination) < 1, "Drag a tile")
        let anchor = studio.tiles[0]
        for kind in family.kinds {
            let t = Tile(kind, at: Vertex.unit(0))
            require((0..<10).reduce(t) { prev, _ in prev.spun(1) } == t, "Exact rotation of " + kind.title)
        }
        click(point(anchor))
        require(studio.selected == anchor, "Select")
        for _ in 0..<10 { studio.rotate(1) }
        require(studio.selected == anchor, "Ten rotations restore exact coordinates")
        studio.use(.erase)
        click(point(anchor))
        require(studio.tiles.isEmpty, "Erase")
        scroll(-1, 20)
        require(canvas.scale < originalScale, "Wheel zooms off an edge")
        studio.start(Example.choices(family)[0])
        let center = point(studio.tiles[0])
        let before = canvas.world(center)
        canvas.zoom(by: 1.25, around: center)
        require(length(canvas.world(center) - before) < 1e-8, "Anchored zoom")
        studio.use(.pan)
        drag(center, center + CGPoint(x: 30, y: 30))
        require(length(point(studio.tiles[0]) - center - CGPoint(x: 30, y: 30)) < 1e-6, "Pan")
    }
    let old = try? Workspace.read(JSONEncoder().encode(studio.document))
    require(old?.version == 1 && old?.octagonal == nil, "Older P2/P3 documents stay readable")
    for family in Family.allCases where !family.isPenrose {
        studio.switchTo(family)
        let sample = studio.tiles
        require(sample.count > 20 && studio.patch.mismatchedVertices.isEmpty, "Example " + family.title)
        studio.set(\.bars, true)
        let usesA1 = family != .squareTriangle
        require(studio.document.refined == usesA1, "Line default · " + family.title)
        if usesA1 {
            require(studio.displayedGrid?.unresolvedCount == 0, "Grid fits · " + family.title)
            let style = studio.preferences.style
            func ink(_ refined: Bool, _ bars: Bool) -> [TileArt.Layer] {
                TileArt.layers(sample, scale: 100, marks: false, bars: bars, style: style, refined: refined)
            }
            let layers = ink(true, true).filter { $0.id.hasPrefix("ammann-") }
            require(layers.count == family.order / 2, "All A1 directions · " + family.title)
            var segments = 0
            for layer in layers {
                layer.path.applyWithBlock { if $0.pointee.type == .addLineToPoint { segments += 1 } }
            }
            require(segments == studio.displayedGrid?.segments.joined().count,
                    "Every clipped segment drawn · " + family.title)
            require(!ink(true, false).contains { $0.id.hasPrefix("ammann-") }, "Hide grid")
            studio.set(\.refined, false)
            let restored = try? Workspace.read(JSONEncoder().encode(studio.document))
            require(restored?.refined == false && studio.displayedGrid == nil,
                    "Retain alternate overlay · " + family.title)
            if family == .socolar {
                require(ink(false, true).filter { $0.id.hasPrefix("direction-") }.count == 6,
                        "Six original edge directions")
            } else {
                require(ink(false, true).filter { $0.id.hasPrefix("ammann-") }.count == 4,
                        "Original square diagonals")
            }
            studio.set(\.refined, true)
            require(studio.tiles == sample, "Overlay changes preserve tiles")
        }
        snapshot(family.rawValue)
        for example in Example.choices(family) {
            let tiles = example.tiles(family)
            let valid = tiles.indices.allSatisfy {
                var rest = tiles
                let tile = rest.remove(at: $0)
                return Patch(rest).check(tile) == .legal
            }
            require(valid, "Valid " + example.rawValue + " · " + family.title)
        }
        for kind in family.kinds {
            studio.start(nil)
            studio.choose(kind)
            let center = canvas.viewPoint(.zero)
            click(center)
            guard let tile = studio.tiles.first else { require(false, "Missing tile"); return }
            require(tile.origin == .zero(order: family.order) && length(point(tile) - center) < 1,
                    "Drop " + kind.title)
            click(point(tile))
            for _ in 0..<kind.orientationCount { studio.rotate(1) }
            require(studio.selected == tile, "Exact rotation of " + kind.title)
            studio.choose(kind)
            let edge = tile.edges[0]
            let mid = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
            canvas.mouseMoved(with: event(.mouseMoved, mid))
            let choices = canvas.preview?.choices ?? []
            require(!choices.isEmpty && Set(choices).count == choices.count, "Distinct choices for " + kind.title)
            canvas.cycle(1)
            let choice = canvas.preview?.tile
            click(mid)
            require(studio.tiles.count == 2 && studio.tiles.last == choice, "Attach next to " + kind.title)
            studio.undo()
            studio.use(.erase)
            click(point(tile))
            require(studio.tiles.isEmpty, "Erase " + kind.title)
        }
        studio.start(.patch)
        require(studio.tiles == sample, "Return to " + family.title)
    }
    // Two thick rhombs below a common double-arrow head form a 144° notch.
    // The same horizontal thin rhomb must be offered from either side.
    studio.switchTo(.rhombs)
    let left = Tile(.thick, turn: 5), right = Tile(.thick, turn: 7)
    let below = Tile(.thin, at: Vertex.unit(7) + .unit(5) + .unit(9))
    studio.use(.place)
    studio.edit([left, right], fit: true)
    studio.choose(.thin)
    studio.set(\.bars, true)
    for side in [left.edges[2], right.edges[1]] {
        let middle = canvas.viewPoint((side.a.point + side.b.point) * 0.5)
        canvas.mouseMoved(with: event(.mouseMoved, middle))
        require(canvas.preview?.tile == below, "Thin rhomb closes the 144° notch")
    }
    let mid = canvas.viewPoint((left.edges[2].a.point + left.edges[2].b.point) * 0.5)
    click(mid)
    require(studio.tiles.last == below && studio.patch.mismatchedEdges.isEmpty, "Both seams agree")
    do {
        for family in Family.allCases {
            studio.switchTo(family)
            studio.start(Example.choices(family)[0])
            let original = studio.document
            let enlarged = try PatchOperation.inflate.result(studio.tiles)
            studio.acceptTransform(enlarged)
            require(studio.family == family && enlarged.count > original.tiles.count, "Inflate \(family.title)")
            studio.undo()
            guard family.isPenrose else { continue }
            let convert: PatchOperation = family == .rhombs ? .convert : .scaled
            studio.acceptTransform(try convert.result(studio.tiles))
            require(studio.family != family && !studio.tiles.isEmpty, "Convert \(family.title)")
            studio.undo()
            require(studio.document.kites == original.kites && studio.document.rhombs == original.rhombs &&
                    studio.family == family, "Undo restores both tabletops")
        }
    } catch { require(false, "Transform failed \(error)") }
    studio.switchTo(.rhombs)
    studio.start(.rosette)
    let intact = Set(studio.tiles)
    studio.remove(0)
    studio.showAnalysis(true)
    require(studio.analysis?.moves.contains(where: { intact.contains($0) }) == true, "Forced repair of a single gap")
    studio.placeForced(all: true)
    require(intact.isSubset(of: studio.tiles), "Place all forced tiles")
    studio.undo()
    require(studio.tiles.count == intact.count - 1, "Undo forced round")
    studio.showAnalysis(false)
    studio.installRhombs(Decapod.exterior("++-++--+--"))
    let holes = HoleSolver.holes(in: studio.tiles)
    require(holes.count == 1 && holes.first?.edges.count == 10, "Decapod hole inspector")
    if case .filled(let patch) = holes[0].solve(against: studio.tiles) {
        require(patch.count == 10, "Ten-tile local filling")
        studio.edit(studio.tiles + patch)
        require(HoleSolver.holes(in: studio.tiles).isEmpty, "Closed decapod")
    } else { require(false, "Cartwheel must be fillable") }
    studio.undo()
    studio.undo()
    do {
        for family in Family.allCases {
            let tiles = Example.choices(family)[0].tiles(family)
            let pdf = try FigureExporter.data(tiles, format: .pdf, marks: true, bars: true, style: TileStyle())
            let svg = try FigureExporter.data(tiles, format: .svg, marks: true, bars: true, style: TileStyle())
            let doc = CGDataProvider(data: pdf as CFData).flatMap { CGPDFDocument($0) }
            require(doc?.numberOfPages == 1 && doc?.page(at: 1)?.getBoxRect(.mediaBox).isEmpty == false &&
                    pdf.range(of: Data("/Subtype /Image".utf8)) == nil, "Vector PDF · " + family.title)
            let parsed = try XMLDocument(data: svg, options: [])
            let source = String(decoding: svg, as: UTF8.self)
            if family == .octagonal || family == .socolar {
                for axis in 0..<(family.order / 2) {
                    require(source.contains("id=\"ammann-\(axis)\""), "Export A1 family \(axis + 1)")
                }
                let alternate = try FigureExporter.data(tiles, format: .svg, marks: true, bars: true,
                                                          style: TileStyle(), refined: false)
                require(alternate != svg, "Export original grid · " + family.title)
            }
            require(parsed.rootElement()?.localName == "svg" && source.contains("<path") &&
                    !source.contains("<image") && !source.contains("nan"), "Vector SVG · " + family.title)
        }
    } catch { require(false, "Export failed \(error)") }
    let state = studio.document
    let copy = try? Workspace.read(JSONEncoder().encode(state))
    require(copy?.version == 2 && Family.allCases.allSatisfy { copy?.board($0) == state.board($0) },
            "Save / reopen all five boards")
    do {
        let files = FileManager.default
        let scratch = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let root = scratch.appendingPathComponent("My tilings", isDirectory: true).resolvingSymlinksInPath()
        let folder = root.appendingPathComponent("Patterns", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: scratch) }
        let file = root.appendingPathComponent("Rosette.json")
        studio.browse(root)
        let first = try BoardFolder.children(studio.folder!)
        studio.expandedFolders.insert(first[0])
        let nested = folder.appendingPathComponent("Cartwheel.json")
        var pattern = state
        pattern.rhombs = Decapod.exterior("++-++--+--")
        try JSONEncoder().encode(pattern).write(to: nested)
        studio.toggleBoards()
        studio.toggleBoards()
        require(studio.showingBoards && studio.expandedFolders.contains(first[0]), "Return to expanded folder tree")
        try studio.saveBoard(file)
        studio.start(nil)
        let children = try BoardFolder.children(root)
        require(children.count == 2 && children[0].hasDirectoryPath, "Folder tree lists nested folders and JSON")
        try studio.readBoard(children[1])
        require(studio.tiles == state.tiles && studio.recent == [file.resolvingSymlinksInPath()] && studio.lastBoard == file.resolvingSymlinksInPath(), "Open saved board and deduplicate Recents")
        require(studio.lastBoard?.path == children[1].path, "Current file highlighted in folder")
        snapshot("boards")
        studio.undo()
        require(studio.tiles.isEmpty, "Undo opening a file")
        studio.redo()
        let leaf = try BoardFolder.children(children[0])
        try studio.readBoard(leaf[0])
        require(studio.tiles == pattern.tiles && studio.recent.count == 2, "Open nested file")
        studio.undo()
        require(studio.tiles == state.tiles && studio.lastBoard == file.resolvingSymlinksInPath(),
                "Undo restores previous board and highlight")
    } catch { require(false, "Library error \(error)") }
    var invalid = state
    invalid.rhombs = [Tile(.thin), Tile(.thin)]
    let accepted = try? Workspace.read(JSONEncoder().encode(invalid))
    require(accepted == nil, "Refuse overlapping file")
    print("All tabletop checks passed.")
    exit(0)
}
#endif
