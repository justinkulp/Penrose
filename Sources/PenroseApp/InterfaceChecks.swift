#if DEBUG
import AppKit
import SwiftUI
import PenroseCore

// Run in an isolated, non-restoring workspace with 'swift run Penrose --check-ui'.
// Exercise actual AppKit event handlers without posting global events or
// requiring Accessibility or Screen Recording permissions.
@MainActor func checkInterface(_ studio: Studio) {
    if CommandLine.arguments.contains("--stress") {
        do { try FeatureStress.run() }
        catch { fputs("Stress checks failed: \(error)\n", stderr); exit(1) }
    }
    checkPreferences()
    checkLifetimeStatistics()
    checkExportPanel()
    runInspectionChecks()
    checkSpeciesColors()
    checkOctagonalOutlines()
    checkConnectedDecorations()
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
    func key(_ text: String, code: UInt16, flags: NSEvent.ModifierFlags = []) {
        canvas.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: text, charactersIgnoringModifiers: text,
            isARepeat: false, keyCode: code)!)
    }
    func drag(_ a: CGPoint, _ b: CGPoint) {
        canvas.mouseDown(with: event(.leftMouseDown, a))
        canvas.mouseDragged(with: event(.leftMouseDragged, b))
        canvas.mouseUp(with: event(.leftMouseUp, b))
    }
    func point(_ tile: Tile) -> CGPoint { canvas.viewPoint(tile.center) }
    func menuItem(_ title: String) -> NSMenuItem? {
        guard let menu = NSApp.mainMenu?.items.compactMap(\.submenu).first(where: { $0.item(withTitle: title) != nil }) else { return nil }
        // SwiftUI populates a command group lazily when the menu is opened.
        menu.delegate?.menuNeedsUpdate?(menu)
        menu.update()
        return menu.item(withTitle: title)
    }
    let export = "Export Figure…"
    require(menuItem(export)?.keyEquivalent == "p" && menuItem(export)?.keyEquivalentModifierMask == .command &&
            menuItem("Clear Current Board") == nil, "File menu offers Command-P export without Clear")
    studio.preferences.controls = Controls(overrides: ["export": "⌘d"])
    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    let deadline = Date().addingTimeInterval(1)
    while menuItem(export)?.keyEquivalent != "d", Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
    let updated = menuItem(export)?.keyEquivalent
    require(updated == "d", "Rebinding updates the native File menu (\(studio.preferences.controls.label(.export)), \(updated ?? "none"))")
    studio.preferences.resetControls()
    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    require(menuItem(export)?.keyEquivalent == "p", "Restoring defaults restores Command-P")
    require(canvas.bounds.width > 400 && canvas.bounds.height > 300, "Native window and canvas")
    require(TileArt.validateBars(), "Ammann bars in all forty orientations")
    if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let file = URL(fileURLWithPath: ".build/tabletop.png")
        try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }
    func snapshot(_ name: String, sheet: Bool = false) {
        // Give SwiftUI a chance to lay out the changed palette.
        RunLoop.main.run(until: Date().addingTimeInterval(sheet ? 0.55 : 0.27))
        guard let view = sheet ? window.attachedSheet?.contentView : window.contentView else { return }
        if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let file = URL(fileURLWithPath: ".build/" + name + ".png")
            try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
        }
    }
    do {
        let stats = LifetimeStatistics(defaults: nil)
        stats.inspect(count: 100)
        for _ in 0..<42 { stats.record(.thick) }
        let panel = NSHostingView(rootView: AchievementsPane(stats: stats)
            .frame(width: 400).padding(20).background(Color.shell)
            .foregroundStyle(Color.ink).preferredColorScheme(.light))
        panel.setFrameSize(panel.fittingSize)
        panel.layoutSubtreeIfNeeded()
        require(LifetimeAchievement.allCases.allSatisfy {
            NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) != nil
        }, "Every visible goal has an icon")
        if let image = panel.bitmapImageRepForCachingDisplay(in: panel.bounds) {
            panel.cacheDisplay(in: panel.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/achievements.png"))
        }
    }
    let panels: [(String, Family)] = [("appearance", .boyleF4), ("appearance-rhombs", .rhombs),
                                    ("appearance-socolar", .socolar), ("controls", .rhombs),
                                    ("lifetime", .rhombs), ("lifetime-empty", .rhombs)]
    for (name, family) in panels {
        let prefs = Preferences(restore: false)
        switch name {
        case "controls": prefs.selectControls()
        case "lifetime", "lifetime-empty":
            prefs.selectLifetime()
            if name == "lifetime" {
                for kind in [Kind.thick, .thin, .kite, .octSquare, .octRhomb, .dodecSquare, .triangle,
                             .c4Octagon, .f4TriangleA, .f4TriangleB, .f4Hexagon] { prefs.lifetime.record(kind) }
                for _ in 0..<15 { prefs.lifetime.record(.thick) }
            }
        default: prefs.selectAppearance(for: family)
        }
        prefs.style.setColor(NSColor(srgbRed: 0.44, green: 0.38, blue: 0.72, alpha: 1), for: .f4TriangleB)
        let pane = NSHostingView(rootView: PreferencePane(preferences: prefs, updates: Updates(), currentFamily: family)
            .background(Color(nsColor: .windowBackgroundColor)))
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 440, height: 550),
                            styleMask: [.titled], backing: .buffered, defer: false)
        panel.contentView = pane
        panel.ignoresMouseEvents = true
        panel.orderBack(nil)
        defer { panel.orderOut(nil) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        panel.setContentSize(pane.fittingSize)
        pane.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.18))
        require(pane.bounds.height < 680 && pane.bounds.width >= 430, "Settings pane fits " + name)
        if let bitmap = pane.bitmapImageRepForCachingDisplay(in: pane.bounds) {
            pane.cacheDisplay(in: pane.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/" + name + ".png"))
        }
    }
    do {
        let prefs = Preferences(restore: false)
        prefs.dots = false
        prefs.cheerEnabled = true
        prefs.style.outlineWidth = 2.25
        prefs.style.setColor(.systemIndigo, for: .c4Square)
        prefs.style.setLineColor(.systemOrange, at: 1, for: .boyleC4)
        let expected = prefs.style
        prefs.style.setColor(.systemTeal, for: .f4Square)
        prefs.style.setLineColor(.systemPink, at: 0, for: .boyleF4)
        prefs.style.setMonochrome(true, for: .boyleF4)
        prefs.resetColors(for: .boyleF4)
        let restored = Preferences(snapshot: prefs.snapshot)
        require(restored.style == expected && !restored.dots && restored.cheerEnabled,
                "Reset F4 leaves C4, outlines, grid and Cheer unchanged")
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
    do {
        // In UTC−8 the local midnight boundaries fall at 08:00 UTC.
        let zone = TimeZone(secondsFromGMT: -8 * 3600)!
        let iso = ISO8601DateFormatter()
        let start = iso.date(from: "2026-12-23T08:00:00Z")!
        let end = iso.date(from: "2027-01-03T08:00:00Z")!
        func automatic(_ date: Date) -> Bool { CheerMode.automatic.isEnabled(on: date, timeZone: zone) }
        require(!automatic(start.addingTimeInterval(-1)) && automatic(start) &&
                automatic(end.addingTimeInterval(-1)) && !automatic(end),
                "Cheer follows local midnight from Dec 23 through Jan 2")
        require(CheerMode.on.isEnabled(on: end, timeZone: zone) &&
                !CheerMode.off.isEnabled(on: start, timeZone: zone), "Cheer overrides the calendar")

        let previous = studio.preferences.cheerEnabled
        let flags = studio.document
        require(studio.showsWelcome && !Updates.notes.isEmpty, "Welcome offers update notes on launch")
        studio.start(.decagon)
        require(!studio.showsWelcome, "Start working to dismiss the welcome")
        studio.set(\.marks, false)
        studio.set(\.bars, false)
        func decorated(_ kind: Kind) -> Bool {
            TileArt.layers([Tile(kind)], scale: 100, marks: false, bars: false,
                           style: studio.preferences.style, cheer: studio.preferences.cheerEnabled)
                .contains { $0.id.hasPrefix("cheer-") && !$0.path.isEmpty }
        }
        studio.preferences.cheerEnabled = true
        require(decorated(.thick) && decorated(.thin) && !decorated(.kite), "Cheer decorates both P3 rhombs")
        let star = CheerArt.layers([Tile(.thick, turn: 1)]).first { $0.id == "cheer-star" }
        require((star?.path.boundingBoxOfPath.midY ?? 0) > Tile(.thick, turn: 1).center.y,
                "Tree tops face outwards on the decagon")
        studio.showsWelcome = true
        snapshot("cheer")
        studio.set(\.bars, true)
        snapshot("cheer-bars")
        studio.set(\.bars, false)
        studio.showsWelcome = false
        studio.preferences.cheerEnabled = false
        require(!decorated(.thick) && !decorated(.thin), "Hide seasonal artwork")
        studio.preferences.cheerEnabled = previous
        studio.undo()
        studio.set(\.marks, flags.marks)
        studio.set(\.bars, flags.bars)
        require(studio.tiles == flags.tiles, "Restore the board after the seasonal preview")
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
        let lifetime = studio.preferences.lifetime
        let totalBefore = lifetime.total
        click(origin)
        require(studio.tiles.count == 1, "Place a tile")
        studio.undo()
        studio.redo()
        require(lifetime.total == totalBefore + 1, "A hand placement counts exactly once through undo and redo")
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
        key(" ", code: 49)
        scroll(-1, 0.2)
        require(abs(canvas.scale - originalScale) < 1e-8 && canvas.preview == nil &&
                abs(canvas.viewPoint(originalCenter).y - mid.y - 24) < 1e-8,
                "Space-scroll pans through competing fits without zooming")
        scroll(1, 0.3)
        canvas.keyUp(with: NSEvent.keyEvent(with: .keyUp, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: " ", charactersIgnoringModifiers: " ",
            isARepeat: false, keyCode: 49)!)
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
        require(lifetime.total == totalBefore + 2 && lifetime.count(chosen!.kind) > 0, "Credit the actual snapped species")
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
        require(lifetime.earned.isSuperset(of: [.thisIsFine, .meantToDoThat]), "Defect placement and redo earn their achievements")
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
    require(!studio.needsTip(.examples) && !studio.needsTip(.cycle) && !studio.needsTip(.pan),
            "Tips retire on using Examples, cycling and panning")
    studio.preferences.showTips = false
    require(!studio.needsTip(.decapod), "Tips can be hidden")
    studio.preferences.showTips = true
    require(studio.needsTip(.decapod), "Unseen tips return when enabled")
    require(Family.boyleC4.title == "8-fold · Boyle’s C4" && Family.boyleF4.title == "12-fold · Boyle’s F4" &&
            Family.boyleC4.rawValue == "boyleC4" && Family.boyleF4.rawValue == "boyleF4",
            "Credit Boyle while keeping the saved family identifiers")
    let oldDecorations = #"{"version":3,"family":"boyleC4","rhombs":[],"kites":[],"boyleC4":[],"strict":true,"marks":true,"bars":false}"#
    let v3 = try? Workspace.read(Data(oldDecorations.utf8))
    require(v3?.redBars == true && v3?.blueBars == true, "Old boards with implicit line layers still show both")
    // Literal legacy input guards against a coordinated encoder/decoder change.
    let legacy = #"{"version":2,"family":"octagonal","rhombs":[],"kites":[],"octagonal":[],"strict":true,"marks":false,"bars":true}"#
    let v2 = try? Workspace.read(Data(legacy.utf8))
    require(v2?.family == .octagonal && v2?.bars == true && v2?.marks == false && v2?.boyleC4 == nil,
            "Read five-board files without adding new families on open")
    let old = try? Workspace.read(JSONEncoder().encode(studio.document))
    require(old?.version == Workspace.currentVersion && old?.octagonal == nil, "Older P2/P3 documents stay readable")
    for family in Family.allCases where !family.isPenrose {
        studio.switchTo(family)
        let sample = studio.tiles
        require(sample.count > 20 && studio.patch.mismatchedVertices.isEmpty && studio.patch.mismatchedEdges.isEmpty,
                "Example " + family.title)
        if family.isBoyle {
            func shows(_ red: Bool, _ blue: Bool) -> Bool {
                let doc = studio.document
                let layers = TileArt.layers(sample, scale: 100, marks: false, bars: doc.bars,
                    style: studio.preferences.style, refined: doc.refined, redBars: doc.redBars, blueBars: doc.blueBars)
                let ink = layers.filter { $0.id.hasPrefix("ammann-") && !$0.path.isEmpty }.map(\.id)
                return doc.redBars == red && doc.blueBars == blue && doc.bars == (red || blue) &&
                    ink.contains("ammann-red") == red && ink.contains("ammann-blue") == blue
            }
            require(shows(false, false), "New decorated boards start with the lines hidden")
            key("a", code: 0)
            require(shows(true, true) && studio.displayedGrid == nil, "Two local patterns · " + family.title)
            studio.showPatterns(red: false, blue: true)
            require(shows(false, true), "Blue only · " + family.title)
            key("a", code: 0)
            require(shows(false, false), "Hide both patterns with A")
            do {
                let previousMarks = studio.document.marks
                studio.set(\.marks, true)
                let symbols = TileArt.layers(sample, scale: 100, marks: true, bars: false, style: TileStyle())
                require(symbols.contains { $0.id == "arrow-black" && !$0.path.isEmpty }, "Local edge arrows · " + family.title)
                if family == .boyleF4 {
                    let ids = Set(symbols.map(\.id))
                    require(ids.isSuperset(of: ["arrow-cyan", "arrow-purple", "arrow-red"]), "F4 colored cuts")
                }
                snapshot(family.rawValue + "-arrows")
                if family == .boyleF4 {
                    let previousFrame = window.frame
                    window.setContentSize(NSSize(width: 860, height: 622))
                    snapshot("shortcuts-compact")
                    studio.preferences.controls = Controls(overrides: ["rotateLeft": "l", "rotateRight": "⇧l", "erase": "x"])
                    snapshot("shortcuts-custom")
                    studio.preferences.showShortcutLabels = false
                    snapshot("shortcuts-hidden")
                    studio.preferences.showShortcutLabels = true
                    studio.preferences.resetControls()
                    window.setFrame(previousFrame, display: true)
                    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
                }
                studio.set(\.marks, previousMarks)
            }
            key("a", code: 0)
            require(shows(true, true), "Show both patterns with A")
            studio.showPatterns(red: true, blue: false)
            require(shows(true, false), "Red only · " + family.title)
            studio.set(\.blueBars, true)
            require(studio.tiles == sample, "Changing patterns preserves the patch")
        } else {
            studio.set(\.bars, true)
        }
        let usesA1 = family == .octagonal || family == .socolar
        require(studio.document.refined == usesA1, "Line default · " + family.title)
        if usesA1 {
            require(studio.displayedGrid?.decorations.allSatisfy { !$0.segments.isEmpty } == true,
                    "Every sample tile has markings · " + family.title)
            do {
                var raw = Workspace()
                raw.family = family
                raw.tiles = OtherTilings.example(family)
                var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(raw)) as! [String: Any]
                json["version"] = 2
                json.removeValue(forKey: "fixedA1")
                let legacy = try Workspace.read(JSONSerialization.data(withJSONObject: json))
                let reopened = try Workspace.read(JSONEncoder().encode(legacy))
                require(legacy.tiles == raw.tiles && reopened == legacy && legacy.migration?.fromVersion == 2,
                        "Retain the saved turns without an order-dependent fit · " + family.title)
                let source = sample[0]
                let stencil = PatchStamp([source], family: family, board: [], patch: Patch([]))!
                let pasted = stencil.placement(at: .zero, scale: 100, free: true).tiles[0]
                require(pasted == source.translated(by: pasted.origin - source.origin),
                        "Free paste preserves a sample tile’s markings · " + family.title)
                let rest = Patch(Array(sample.dropFirst()))
                let lifted = Preview(point: source.center, scale: 100, patch: rest, kind: source.kind,
                                     turn: source.turn, strict: true, dragging: true, free: false, lifted: pasted)
                require(lifted.tile == source && lifted.edge != nil,
                        "Snap restores the exact registered tile · " + family.title)
            } catch { require(false, "Read legacy markings · \(error)") }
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
            require(restored?.version == Workspace.currentVersion && restored?.refined == false && studio.displayedGrid == nil,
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
            if family == .socolar {
                // A single outline admits three legal square motifs whose bars
                // and edge arrows agree. Only the key at the free corner differs.
                let square = Tile(.dodecSquare, at: Vertex(3, 4, 0, -2, order: 12), turn: 5)
                let sides = Set(square.edges.map(\.reversed))
                guard let edge = studio.patch.boundary.first(where: sides.contains) else {
                    require(false, "Missing three-key Socolar attachment")
                    return
                }
                studio.choose(.dodecSquare)
                let p = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
                canvas.mouseMoved(with: event(.mouseMoved, p))
                let choices = canvas.preview?.choices ?? []
                let options = choices.filter { $0.matchingPose == square.matchingPose }
                // The second square sector admits 6, 8 or 10 at its first corner.
                // Rotating five steps gives 11, 1 or 3. The other claims are fixed.
                let keys = AmmannGrid(placed: options).decorations.map { $0.arrows.compactMap(\.socolarKey) }
                require(keys.count == 3 && Set(keys) == [[1,10,3,8], [3,10,3,8], [11,10,3,8]] &&
                        options.allSatisfy { studio.patch.check($0) == .legal },
                        "Strict offers exactly the three free keys on this Socolar square")
                let visible = studio.document.marks
                studio.set(\.marks, false)
                studio.set(\.bars, false)
                require(canvas.preview?.choices == choices, "Hidden keys and lines preserve the complete Strict menu")
                for option in options {
                    canvas.mouseMoved(with: event(.mouseMoved, p))
                    for _ in choices where canvas.preview?.tile != option { key("\t", code: 48) }
                    require(canvas.preview?.tile == option && !studio.hintIsError,
                            "Tab selects the other legal vertex key")
                    click(p)
                    require(studio.tiles == sample + [option], "Place the selected motif without refitting")
                    studio.undo()
                }
                studio.set(\.marks, visible)
                studio.set(\.bars, true)
            }
        }
        snapshot(family.rawValue)
        for example in Example.choices(family) {
            let tiles = AmmannGrid.preservingFit(example.tiles(family))
            let valid = tiles.indices.allSatisfy {
                var rest = tiles
                let tile = rest.remove(at: $0)
                return Patch(rest).check(tile) == .legal
            }
            require(valid, "Valid " + example.rawValue + " · " + family.title)
        }
        if usesA1 {
            let kind: Kind = family == .octagonal ? .octSquare : .dodecSquare
            let quarter = family.order / 4
            studio.start(nil)
            key("e", code: 14)
            require(studio.tool == .erase, "Classic E selects Erase")
            studio.choose(kind)
            key("r", code: 15)
            require(studio.turn == 1, "R turns the brush left")
            key("R", code: 15, flags: .shift)
            require(studio.turn == 0, "Shift-R turns the brush right")
            studio.preferences.controls = Controls(overrides: ["rotateLeft": "l", "rotateRight": "⇧l", "erase": "x"])
            require(studio.preferences.leftKey == "L" && studio.preferences.rightKey == "⇧L" &&
                    studio.preferences.shortcut(for: .erase) == "X", "Key labels follow custom controls")
            studio.preferences.showShortcutLabels = false
            key("L", code: 37, flags: .shift)
            require(studio.turn == family.order - 1 && studio.tool == .place, "Custom key turns the brush right")
            key("l", code: 37)
            require(studio.turn == 0, "Custom key turns the brush left")
            click(canvas.viewPoint(.zero))
            let square = studio.tiles[0]
            click(point(square))
            var turns = Set<Int>()
            for step in 1...family.order {
                key("l", code: 37)
                turns.insert(studio.selected?.turn ?? -1)
                if step.isMultiple(of: quarter) {
                    require(studio.selected?.matchingPose == square, "A quarter turn preserves the exact footprint")
                }
            }
            require(turns == Set(0..<family.order) && studio.selected == square,
                    "Every decorated square turn by keyboard · " + family.title)
            key("x", code: 7)
            require(studio.tool == .erase, "Custom key selects Erase")
            studio.preferences.showShortcutLabels = true
            studio.preferences.resetControls()
            require(studio.preferences.leftKey == "R" && studio.preferences.rightKey == "⇧R" &&
                    studio.preferences.shortcut(for: .erase) == "E", "Key labels follow classic controls")
            // In Defect every free square turn remains available, even if
            // the chosen arrows would conflict with the neighboring tile.
            let neighbor: Kind = family == .octagonal ? .octSquare : .hexagon
            for step in 0..<family.order {
                let patch = Patch([Tile(neighbor, turn: step % quarter)])
                let e = patch.boundary.first { $0.direction == step % quarter }!
                let snap = Preview(point: (e.a.point + e.b.point) * 0.5, scale: 100, patch: patch,
                                   kind: kind, turn: step, strict: false, dragging: false, free: false)
                let base = Tile(kind, at: e.b, turn: e.reversed.direction).matchingPose
                let selected = Tile(kind, at: base.vertices[step / quarter], turn: step)
                require(snap.choices.contains(selected), "Defect offers the chosen free square turn")
            }

            // Carry a noncanonical square from empty space to an occupied
            // patch. Verify the board layer during hover, lift and drop.
            studio.choose(kind)
            studio.set(\.strict, false)
            let hub = Tile(neighbor)
            let base = Tile(kind, at: hub.edges[0].b, turn: hub.edges[0].reversed.direction).matchingPose
            let joined = Tile(kind, at: base.vertices[3], turn: base.turn + 3 * quarter)
            let loose = joined.translated(by: Vertex(3, 0, 0, 0, order: family.order))
            studio.edit([hub, loose], fit: true)
            let before = AmmannGrid(placed: [hub, loose]).decorations
            let after = AmmannGrid(placed: [hub, joined]).decorations
            canvas.mouseMoved(with: event(.mouseMoved, point(joined)))
            require(canvas.visibleGrid() == before && canvas.preview?.edge != nil, "Hover leaves placed markings intact")
            canvas.mouseDown(with: event(.leftMouseDown, point(loose)))
            canvas.mouseDragged(with: event(.leftMouseDragged, point(joined)))
            require(canvas.preview?.tile == joined && canvas.visibleGrid() == [before[0]], "A lifted square keeps its chosen turn")
            canvas.mouseUp(with: event(.leftMouseUp, point(joined)))
            require(studio.tiles == [hub, joined] && canvas.visibleGrid() == after && after[0] == before[0],
                    "Drop preserves both tiles · " + family.title)
            studio.undo()
            require(studio.tiles == [hub, loose] && canvas.visibleGrid() == before, "Undo restores both poses")
            studio.redo()
            let reopened = try? Workspace.read(JSONEncoder().encode(studio.document))
            require(reopened?.tiles == [hub, joined] && canvas.visibleGrid() == after,
                    "Redo and reopen preserve a manually chosen seam · " + family.title)
            studio.remove(0)
            require(canvas.visibleGrid() == [after[1]], "Removing a neighbor keeps the remaining markings")

            let strip = (0..<(family == .octagonal ? 3 : 2)).map {
                Tile(kind, at: Vertex($0, 0, 0, 0, order: family.order))
            }
            studio.edit(Array(strip.dropLast()), fit: true)
            let last = strip.last!
            click(point(last))
            let ink = strip.map { AmmannGrid(placed: [$0]).decorations[0] }
            require(studio.tiles == strip && canvas.visibleGrid() == ink && AmmannGrid(strip).unresolvedCount > 0,
                    "All bars survive a seam without a common projection · " + family.title)
            studio.set(\.strict, true)
        }
        if family.isBoyle {
            // Withhold a mirrored tile from the canonical sample. Move
            // the other face from open space into its exact footprint.
            for index in family == .boyleF4 ? [2, 0] : [2] {
                var rest = sample
                let target = rest.remove(at: index)
                let loose = Tile(target.kind, at: Vertex(7, 0, 0, 0, order: family.order),
                                 turn: target.turn, mirrored: !target.mirrored)
                let before = rest + [loose]
                studio.edit(before, fit: true)
                drag(point(loose), point(target))
                require(studio.tiles == before, "Strict returns the original tile when its face cannot fit · " + target.kind.title)
                canvas.mouseDown(with: event(.leftMouseDown, point(loose)))
                canvas.mouseDragged(with: event(.leftMouseDragged, point(target)))
                key("f", code: 3)
                canvas.mouseUp(with: event(.leftMouseUp, point(target)))
                require(studio.tiles == rest + [target], "Explicit flip fits the gap · " + target.kind.title)
                studio.undo()
                require(studio.tiles == before, "Undo restores the original face and position")
            }
            studio.edit(Array(sample.prefix(12)), fit: true)
            studio.showAnalysis(true, extrapolating: .red)
            let red = studio.analysis?.lineMoves ?? []
            studio.showAnalysis(true, extrapolating: .blue)
            let blue = studio.analysis?.lineMoves ?? []
            require(red != blue, "Red and blue constrain different fits · " + family.title)
            key("a", code: 0)
            require(studio.inference == .blue && studio.analysis?.lineMoves == blue, "Hiding lines preserves inference")
            key("a", code: 0)
            studio.showAnalysis(false)
        }
        let numberKeys: [UInt16] = [18, 19, 20, 21, 23, 22]
        for (i, kind) in family.kinds.enumerated() {
            studio.start(nil)
            key(String(i + 1), code: numberKeys[i])
            require(studio.brush == kind, "Choose \(kind.title) with \(i + 1)")
            require(studio.canFlip == kind.canMirror && !studio.isFlipped, "Initial face of " + kind.title)
            let fittedScale = canvas.scale
            canvas.zoom(by: 1.25)
            key("f", code: 3)
            require(studio.isFlipped == kind.canMirror && canvas.scale == fittedScale * 1.25,
                    "F flips only mirrorable brushes and preserves zoom · " + kind.title)
            key("F", code: 3, flags: .shift)
            require(canvas.scale == fittedScale && studio.isFlipped == kind.canMirror,
                    "Shift-F fits without changing the brush face · " + kind.title)
            let center = canvas.viewPoint(.zero)
            click(center)
            guard let tile = studio.tiles.first else { require(false, "Missing tile"); return }
            require(tile.origin == .zero(order: family.order) && length(point(tile) - center) < 1,
                    "Drop " + kind.title)
            require(tile.mirrored == kind.canMirror, "Brush face retained for " + kind.title)
            if kind.canMirror {
                click(point(tile))
                key("f", code: 3)
                require(studio.selected?.mirrored == false && studio.selected?.vertices == tile.vertices,
                        "F flips selected markings in place · " + kind.title)
                studio.undo()
                require(studio.tiles == [tile], "Undo flip")
                studio.redo()
                require(studio.tiles.first?.mirrored == false, "Redo flip")
                studio.undo()
                studio.choose(kind) // Drag with the opposite face active on the brush.
                let drop = point(tile) + CGPoint(x: 110, y: 0)
                canvas.mouseDown(with: event(.leftMouseDown, point(tile)))
                canvas.mouseDragged(with: event(.leftMouseDragged, drop))
                key("f", code: 3)
                require(canvas.preview?.tile?.mirrored == false && !studio.brushMirrored,
                        "Flip the drag preview independently of the brush")
                canvas.mouseUp(with: event(.leftMouseUp, drop))
                require(studio.tiles.first?.mirrored == false, "Drop the flipped tile")
                studio.undo()
                drag(point(tile), point(tile) + CGPoint(x: 110, y: 0))
                require(studio.tiles.first?.mirrored == true && studio.tiles.first?.origin != tile.origin,
                        "Drag preserves the flipped marking · " + kind.title)
                studio.undo()
            }
            click(point(tile))
            for _ in 0..<kind.orientationCount { studio.rotate(1) }
            require(studio.selected == tile, "Exact rotation of " + kind.title)
            studio.choose(kind)
            guard let edge = tile.edges.first(where: { e in
                family.kinds.contains { !studio.patch.placements(on: e, kind: $0, strict: true).isEmpty }
            }) else { require(false, "No strict neighbour for " + kind.title); return }
            let mid = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
            canvas.mouseMoved(with: event(.mouseMoved, mid))
            let choices = canvas.preview?.choices ?? []
            require(!choices.isEmpty && Set(choices).count == choices.count, "Distinct choices for " + kind.title)
            canvas.cycle(1)
            let choice = canvas.preview?.tile
            if family.isBoyle {
                key("a", code: 0)
                require(canvas.preview?.choices == choices && canvas.preview?.tile == choice,
                        "Hiding both patterns preserves strict choices for " + kind.title)
                key("a", code: 0)
            }
            click(mid)
            require(studio.tiles.count == 2 && studio.tiles.last == choice, "Attach next to " + kind.title)
            studio.undo()
            studio.use(.erase)
            click(point(tile))
            require(studio.tiles.isEmpty, "Erase " + kind.title)
        }
        studio.start(.patch)
        require(studio.tiles == sample, "Return to " + family.title)
        // Leave the two boards with opposite visibility for the saved-file check.
        if family == .boyleC4 { studio.set(\.blueBars, false) }
        if family == .boyleF4 { studio.set(\.redBars, false) }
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
        for family in Family.allCases where !family.isBoyle {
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
        try checkConversionWarnings(require)
        for (from, to) in [(Family.octagonal, Family.boyleC4), (.socolar, .boyleF4)] {
            studio.switchTo(from)
            studio.edit(AmmannGrid.preservingFit(OtherTilings.example(from)), fit: true)
            let original = studio.document
            if from == .socolar {
                studio.operation = .convert
                snapshot("socolar-to-f4", sheet: true)
                require(window.attachedSheet != nil && studio.document == original, "Conversion preview preserves the source")
                studio.operation = nil
                RunLoop.main.run(until: Date().addingTimeInterval(0.45))
            }
            let forward = try PatchOperation.convert.result(studio.tiles)
            studio.acceptTransform(forward)
            require(studio.family == to && studio.document.redBars && studio.document.blueBars &&
                    studio.document.board(from) == original.tiles, "Keep source and show both patterns · " + to.title)
            let back = try PatchOperation.convert.result(forward)
            let checked = try BoyleConversion.convert(forward)
            require(back == checked.tiles, "Preview retains the checked inverse markings · " + from.title)
            studio.acceptTransform(back)
            require(studio.family == from && back.count == original.tiles.count, "Reverse · " + from.title)
            studio.undo()
            require(studio.tiles == forward && studio.family == to, "Undo inverse · " + to.title)
            studio.undo()
            require(studio.document == original, "Undo restores boards and layers · " + from.title)
            studio.acceptTransform(forward, red: false, blue: true)
            require(!studio.document.redBars && studio.document.blueBars, "Transfer preview line selection · " + to.title)
            studio.undo()
            require(studio.document == original, "Undo a single-layer conversion")
        }
    } catch { require(false, "Transform failed \(error)") }
    studio.switchTo(.rhombs)
    studio.start(.star)
    let star = studio.tiles
    studio.showAnalysis(true)
    require(studio.analysis?.moves.isEmpty == true, "Star is locally undecided")
    studio.showAnalysis(true, extrapolating: .all)
    require(studio.analysis?.lineMoves.count == 5 && studio.inferredFits.count == 10,
            "Extrapolation forces five thin rhombs across ten edges")
    studio.statisticsVisible = true
    snapshot("line-forcing")
    let rim = studio.patch.boundary[0]
    let midpoint = canvas.viewPoint((rim.a.point + rim.b.point) * 0.5)
    canvas.mouseMoved(with: event(.mouseMoved, midpoint))
    require(canvas.preview?.tile?.kind == .thin && canvas.preview?.choices.count == 2,
            "Line-based preview keeps both local alternatives")
    key("\t", code: 48)
    require(canvas.preview?.tile?.kind == .thick && studio.hintIsError,
            "Manual override warns before breaking a line")
    studio.placeForced(all: true)
    require(Set(studio.tiles) == Set(Example.decagon.tiles(.rhombs)), "Apply the five inferred placements")
    studio.undo()
    require(studio.tiles == star && studio.analysis?.lineMoves.count == 5, "Undo recomputes line hints")
    let conflict = [Tile(.thick), Tile(.thick, at: Vertex(-2, 0, -2, 0), turn: 5)]
    studio.edit(conflict)
    require(studio.analysis?.lineConflict == true && studio.analysis?.moves.isEmpty == false, "Detect conflicting suggestions")
    studio.placeForced(all: true)
    studio.placeForced(all: false)
    require(studio.tiles == conflict, "Conflicting suggestions cannot be auto-placed")
    studio.undo()
    let partialConflict = [Tile(.thick), Tile(.thick, turn: 8),
                           Tile(.thick, at: Vertex(0,0,1,1), turn: 8),
                           Tile(.thick, at: Vertex(0,0,-1,-1))]
    studio.edit(partialConflict, fit: true)
    let localEdge = partialConflict[0].edges[1]
    require(studio.analysis?.canPlace == false && studio.inferredFits.count == 4 &&
            studio.inferredFits[localEdge]?.kind == .thin,
            "An unrelated blocked edge pauses the round without hiding the other line hints")
    let localMid = canvas.viewPoint((localEdge.a.point + localEdge.b.point) * 0.5)
    canvas.mouseMoved(with: event(.mouseMoved, localMid))
    require(canvas.preview?.tile == studio.inferredFits[localEdge], "Preview the locally determined line fit")
    studio.undo()
    studio.statisticsVisible = false
    studio.showAnalysis(false)
    do {
        func waitForMoves() {
            let deadline = Date().addingTimeInterval(6)
            while studio.isAutoCompleting && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            require(!studio.isAutoCompleting, "Greedy completion finishes")
        }
        let seed = Tile(.thick), added = Tile(.thin, turn: 2)
        studio.edit([seed], fit: true)
        studio.choose(.thin)
        studio.showAnalysis(true)
        require(!studio.autoComplete && studio.inference == .off, "Completion starts off")
        studio.autoComplete = true
        require(studio.inference == .all && studio.tiles == [seed], "Enabling lines waits for a placement")
        guard let edge = seed.edges.first(where: { added.edges.contains($0.reversed) }) else {
            require(false, "Expected the reference rhombs to share a marked edge")
            return
        }
        let target = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
        canvas.mouseMoved(with: event(.mouseMoved, target))
        require(canvas.preview?.tile == added, "Aim at a shared rhomb edge")
        let handCount = studio.preferences.lifetime.total
        click(target)
        waitForMoves()
        require(studio.preferences.lifetime.total == handCount + 1, "Only the triggering click counts during Auto Complete")
        let expanded = studio.tiles
        require(expanded.count == 7 && expanded.prefix(2) == [seed, added] && studio.analysis?.canPlace == false,
                "Two forced rounds grow a clicked pair from 2 to 5 to 7")
        studio.undo()
        require(studio.tiles == [seed], "Undo the click and both rounds together")
        studio.redo()
        require(studio.tiles == expanded, "Redo the whole completion")
        studio.undo()
        studio.place([added])
        studio.placeHoleFill([added], for: studio.boardRevision)
        require(studio.tiles == [seed, added] && studio.isAutoCompleting, "Hole fills wait for pending Auto Complete")
        studio.autoComplete = false
        require(!studio.isAutoCompleting && studio.tiles == [seed, added], "Turning off cancels the pending rounds")
        studio.undo()
        studio.autoComplete = true
        studio.place([added])
        studio.undo()
        RunLoop.main.run(until: Date().addingTimeInterval(0.10))
        require(studio.tiles == [seed] && !studio.isAutoCompleting, "Undo drops stale background results")
        studio.place([Tile(.thick, at: Vertex(-5, 0, -2, 0))])
        waitForMoves()
        require(studio.tiles.count == 2 && studio.analysis?.lineConflict == true, "Auto Complete stops at a line conflict")
        studio.nextConflict()
        require(studio.conflictIndex == 0 && studio.hint.contains("Conflict 1"), "Locate the first conflicting line")
        snapshot("conflict")
        studio.nextConflict()
        require(studio.conflictIndex == 1, "Click again to focus the next line")
        let ring = Decapod.exterior("++-++--+--")
        let sides = Set(HoleSolver.holes(in: ring)[0].edges.map(\.reversed))
        let collar = ring.filter { !sides.isDisjoint(with: $0.edges) }
        studio.edit(Array(collar.dropLast()), fit: true)
        studio.showAnalysis(true, extrapolating: .exterior)
        studio.place([collar.last!])
        waitForMoves()
        require(studio.tiles.count == 21 && studio.analysis?.exterior?.cores.count == 1 &&
                studio.analysis?.moves.isEmpty == true, "Exterior completion protects the decapod across rounds")
        studio.undo()
        require(studio.tiles == Array(collar.dropLast()), "Undo exterior growth with its triggering placement")
        studio.showAnalysis(false)
        require(!studio.autoComplete && studio.conflictIndex == nil, "Closing forced moves resets automatic placement")
        studio.edit(star, fit: true)
        for square in [Tile(.octSquare, at: Vertex(1, 1, -1, -1, order: 8)),
                       Tile(.dodecSquare, at: Vertex(0, 0, -1, 0, order: 12), turn: 2)] {
            let family = square.kind.family
            studio.switchTo(family)
            let sample = AmmannGrid.preservingFit(OtherTilings.example(family))
            let original = sample.first { $0.matchingPose == square }!
            let open = sample.filter { $0 != original }
            let edge = original.edges[0].reversed
            studio.edit(open, fit: true)
            studio.choose(square.kind)
            let target = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
            canvas.mouseMoved(with: event(.mouseMoved, target))
            guard let picked = canvas.preview?.tile else {
                require(false, "Strict brush must recover the deleted square without hints")
                return
            }
            require(canvas.preview?.choices.count == 1 && AmmannGrid.sameMarkedTile(picked, original),
                    "Strict filters differently marked copies of the same square · " + family.title)
            key("\t", code: 48)
            require(canvas.preview?.tile == picked && studio.tiles == open,
                    "Tab keeps the only marked fit without placing it")
            studio.set(\.strict, false)
            guard let choices = canvas.preview?.choices, let i = choices.firstIndex(of: square) else {
                require(false, "Defect must offer the mismatched free square")
                return
            }
            canvas.cycle(i - (canvas.preview?.index ?? 0))
            require(canvas.preview?.tile == square && studio.hintIsError,
                    "Defect warns about different markings on the same footprint")
            click(target)
            require(studio.tiles == open + [square], "Defect places the exact free motif")
            studio.undo()
            studio.set(\.strict, true)
            studio.showAnalysis(true)
            let deadline = Date().addingTimeInterval(5)
            while studio.analysis == nil && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            guard let exact = studio.inferredFits[edge] else {
                require(false, "Expected one marked fit at the deleted square")
                return
            }
            // Showing the analysis bar can change the fitted viewport.
            let resolvedTarget = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
            canvas.mouseMoved(with: event(.mouseMoved, resolvedTarget))
            require(canvas.preview?.tile == exact && AmmannGrid.sameMarkedTile(original, exact),
                    "The forced edge previews the original complete markings · " + family.title)
            key("\t", code: 48)
            require(canvas.preview?.choices == [exact] && canvas.preview?.tile == exact && studio.tiles == open,
                    "Opening forced moves does not expose illegal Strict choices")
            click(resolvedTarget)
            require(studio.tiles == open + [exact], "Click preserves exactly the marked preview")
            studio.undo()
            studio.edit(Array(open.dropLast()))
            studio.autoComplete = true
            studio.place([open.last!])
            waitForMoves()
            require(Array(studio.tiles.prefix(open.count)) == open && studio.tiles.contains(exact) &&
                    studio.analysis?.moves.isEmpty == true && (try? OtherTilings.inflate(studio.tiles)) != nil,
                    "Auto Complete restores the square, preserves placed tiles and leaves an inflatable result")
            studio.undo()
            require(studio.tiles == Array(open.dropLast()), "Undo the marked cascade and initiating placement")
            studio.showAnalysis(false)
        }
        studio.switchTo(.rhombs)
    }
    do {
        func awaitExterior() {
            let deadline = Date().addingTimeInterval(6)
            while studio.analysis == nil && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            require(studio.analysis?.exterior != nil, "Exterior analysis completed")
        }
        let collar = Decapod.exterior("-+-++--+--")
        let rim = HoleSolver.holes(in: collar)[0].edges
        studio.installRhombs(collar)
        studio.showAnalysis(true, extrapolating: .exterior)
        awaitExterior()
        require(studio.analysis?.exterior?.interruptions.count == 2 && studio.inferredFits.count == 30,
                "One flipped ray interrupts two continuations but leaves all 30 exterior fits")
        let mid = canvas.viewPoint((rim[0].a.point + rim[0].b.point) * 0.5)
        canvas.mouseMoved(with: event(.mouseMoved, mid))
        require(studio.hintIsError && !studio.inferredFits.keys.contains(rim[0].reversed),
                "Warn about manual placement on the protected rim")
        canvas.resetInput()
        snapshot("exterior")
        studio.placeForced(all: true)
        awaitExterior()
        require(studio.tiles.count == 100 && studio.analysis?.exterior?.cores.first?.edges == rim,
                "Place a full exterior round without changing the core")
        studio.undo()
        awaitExterior()
        require(studio.tiles == collar && studio.inferredFits.count == 30, "Undo exterior round")
        studio.placeForced(all: false)
        awaitExterior()
        require(studio.tiles.count == 71 && studio.analysis?.exterior?.cores.first?.edges == rim,
                "Place one exterior tile")
        let wrong = Tile(.thin, at: Vertex(2, -2, -1, -3), turn: 2)
        let collision = Decapod.exterior("++++++++++") + [wrong]
        studio.edit(collision, fit: true)
        awaitExterior()
        let allowed = studio.analysis!.moves
        require(studio.analysis!.lineConflict && studio.analysis!.canPlace &&
                studio.analysis!.exterior!.collisions.contains(wrong), "Localize a same-side contradiction")
        snapshot("exterior-collision")
        studio.placeForced(all: true)
        awaitExterior()
        require(studio.tiles == collision + allowed && studio.patch.mismatchedEdges.isEmpty,
                "A collision elsewhere permits one compatible round")
        studio.undo()
        studio.showAnalysis(false)
        require(studio.tiles == collision && studio.analysis == nil && studio.inferredFits.isEmpty,
                "Dismiss exterior analysis during a background check")
    }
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
    let word = "++-++--+--"
    let defaultPlan = DecapodPlan(word: word, lengthText: String(DecapodPlan.defaultLength), filled: false)!
    require(["", "-1", "1", "2.5", "20a", "10001"].allSatisfy { DecapodPlan.parseLength($0) == nil } &&
            DecapodPlan.parseLength(" 10000 ") == 10_000, "Validate worm lengths before building")
    require(DecapodPlan(word: word, lengthText: "2", filled: false)?.tiles() == Decapod.exterior(word) &&
            DecapodPlan(word: "-+-++--+--", lengthText: "8", filled: true) == nil &&
            DecapodPlan(word: "-+-++--+--", lengthText: "8", filled: false)?.tiles().count == 250,
            "Legacy collar and unfillable decapod with outward worms")
    let long = DecapodPlan(word: word, lengthText: "25", filled: true)!
    require(long.tiles(preview: true).count == 620 && long.count == 770 &&
            long.tiles().count == long.count, "Preview cap keeps the full specified worm length")
    studio.decapodVisible = true
    snapshot("decapod", sheet: true)
    studio.decapodVisible = false
    RunLoop.main.run(until: Date().addingTimeInterval(0.45))
    let previousTiles = studio.tiles
    studio.installRhombs(defaultPlan.tiles())
    require(studio.tiles.count == 250 && studio.tiles.count == defaultPlan.count &&
            studio.patch.mismatchedEdges.isEmpty, "Decapod grows ten eight-cell worms by default")
    do {
        let loaded = try Workspace.read(JSONEncoder().encode(studio.document))
        require(loaded.tiles == studio.tiles, "Reopen decapod with editable worms")
    } catch { require(false, "Worm board failed to reopen") }
    studio.undo()
    require(studio.tiles == previousTiles, "Undo all ten worms together")
    studio.redo()
    require(studio.tiles == defaultPlan.tiles(), "Redo decapod and worms")
    snapshot("worms")
    let bars = canvas.subviews.compactMap { $0 as? NSScroller }.filter { !$0.isHidden }
    require(bars.count == 2, "Horizontal and vertical canvas scrollbars")
    let fitted = canvas.viewPoint(.zero)
    let fittedScale = canvas.scale
    for bar in bars {
        let horizontal = bar.frame.width > bar.frame.height
        let knob = bar.rect(for: .knob)
        let thumb = bar.convert(CGPoint(x: knob.midX, y: knob.midY), to: nil)
        require(!knob.isEmpty && view.hitTest(thumb) === bar && bar.testPart(thumb) == .knob,
                "Native scrollbar thumb takes pointer input")
        require(abs(bar.doubleValue - 0.5) < 1e-6, "Fit centers native scroller")
        bar.doubleValue = 0.75
        _ = bar.sendAction(bar.action, to: bar.target)
        let delta = canvas.viewPoint(.zero) - fitted
        let correct = horizontal ? delta.x < -1 && abs(delta.y) < 1e-6 : delta.y > 1 && abs(delta.x) < 1e-6
        require(correct && canvas.scale == fittedScale && studio.tiles.count == 250,
                "Dragging a scrollbar pans one axis without placing or zooming")
        canvas.mouseMoved(with: event(.mouseMoved, CGPoint(x: bar.frame.midX, y: bar.frame.midY)))
        require(canvas.preview == nil, "No tile preview over scroller")
        canvas.fit()
        require(length(canvas.viewPoint(.zero) - fitted) < 1e-6, "Fit restores the whole worm board")
    }
    // A synthetic bitmap alone misses the Retina base transform used by
    // the actual window. Force the live hover path on a stationary board.
    for x: CGFloat in [32, 40, 48] {
        canvas.mouseMoved(with: event(.mouseMoved, CGPoint(x: x, y: 45)))
        canvas.displayIfNeeded()
    }
    require(canvas.cachedPixelSize == canvas.convertToBacking(canvas.bounds).integral.size,
            "Pointer motion preserves native backing resolution")
    canvas.resetInput()
    // Reusing the bitmap must preserve the pixels, even across an edit
    // that leaves the camera unchanged or a fractional device offset.
    do {
        let frame = canvas.bounds
        func raster(density: CGFloat = 1, offset: CGFloat = 0) -> Data {
            let context = CGContext(data: nil, width: Int(frame.width * density), height: Int(frame.height * density),
                                    bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.translateBy(x: offset, y: offset)
            context.scaleBy(x: density, y: density)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            canvas.draw(frame)
            return Data(bytes: context.data!, count: context.bytesPerRow * context.height)
        }
        let retina = raster(density: 2, offset: 0.5)
        require(raster(density: 2, offset: 0.5) == retina && raster(density: 2, offset: 0.5) == retina,
                "Retina cache matches direct drawing at a half-pixel offset")
        let original = raster()
        require(raster() == original && raster() == original, "Cached worm artwork matches direct rendering")
        let lines = studio.document.bars
        studio.set(\.bars, !lines)
        require(raster() != original, "Line toggles invalidate the cached artwork")
        studio.set(\.bars, lines)
        studio.remove(0)
        require(raster() != original, "Removing a tile invalidates the cached artwork")
        studio.undo()
        require(raster() == original, "Undo restores the exact board image")

        // A distant addition crosses the large-board rendering threshold.
        // At a fixed camera it must not change any pixel of the existing patch.
        let marks = studio.document.marks
        let patch = Array(long.tiles().prefix(500))
        studio.edit(patch, fit: true)
        studio.set(\.bars, true)
        studio.set(\.marks, true)
        for scale: CGFloat in [5, 0.75] {
            canvas.zoom(by: scale / canvas.scale)
            let before = raster()
            studio.place([Tile(.thick, at: Vertex(10_000, 0, 0, 0))])
            require(studio.tiles.starts(with: patch) && raster() == before && raster() == before,
                    "Tile 501 preserves the visible lines and arrows at scale \(scale)")
            studio.undo()
        }
        studio.undo()
        studio.set(\.marks, marks)
        studio.set(\.bars, lines)
    }
    do {
        let extended = Decapod.exterior(word, wormLength: 150)
        studio.installRhombs(extended)
        let edge = studio.patch.boundary.last!
        let mid = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
        canvas.zoom(by: 80 / canvas.scale, around: mid)
        for strict in [true, false] {
            studio.set(\.strict, strict)
            canvas.mouseMoved(with: event(.mouseMoved, mid))
            let reference = Preview(point: canvas.world(mid), scale: canvas.scale, patch: studio.patch,
                                    kind: studio.brush, turn: studio.turn, strict: strict,
                                    dragging: false, free: false)
            require(canvas.preview?.edge == edge && canvas.preview?.choices == reference.choices,
                    "Indexed worm tip preview matches a full board search")
        }
        studio.set(\.strict, true)
        studio.undo()
    }
    let holes = HoleSolver.holes(in: studio.tiles)
    require(holes.count == 1 && holes.first?.edges.count == 10, "Decapod hole inspector")
    if case .filled(let patch) = holes[0].solve(against: studio.tiles) {
        require(patch.count == 10, "Ten-tile local filling")
        let revision = studio.boardRevision
        let original = studio.tiles
        studio.placeHoleFill(patch + [patch[0]], for: revision)
        require(studio.tiles == original && studio.boardRevision == revision, "Reject a conflicting fill as a whole")
        studio.placeHoleFill(patch, for: revision)
        require(HoleSolver.holes(in: studio.tiles).isEmpty, "Closed decapod")
        let closed = studio.tiles
        studio.placeHoleFill(patch, for: revision)
        require(studio.tiles == closed, "A stale hole fill cannot duplicate tiles on a changed board")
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
                require(source.contains("id=\"arrows\"") && source.contains("id=\"vertex-arrows\""),
                        "Export edge and vertex arrows · " + family.title)
                for axis in 0..<(family.order / 2) {
                    require(source.contains("id=\"ammann-\(axis)\""), "Export A1 family \(axis + 1)")
                }
                let alternate = try FigureExporter.data(tiles, format: .svg, marks: true, bars: true,
                                                          style: TileStyle(), refined: false)
                require(alternate != svg, "Export original grid · " + family.title)
            }
            if family.isBoyle {
                let redID = "id=\"ammann-red\"", blueID = "id=\"ammann-blue\""
                require(source.contains(redID) && source.contains(blueID), "Export both patterns · " + family.title)
                var style = TileStyle()
                style.setLineColor(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), at: 0, for: family)
                style.setLineColor(NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1), at: 1, for: family)
                for red in [true, false] {
                    let data = try FigureExporter.data(tiles, format: .svg, marks: false, bars: true,
                        style: style, redBars: red, blueBars: !red)
                    let xml = String(decoding: data, as: UTF8.self)
                    let color = red ? "#FF0000" : "#0000FF"
                    require(xml.contains(redID) == red && xml.contains(blueID) != red &&
                            xml.contains("stroke=\"\(color)\""), "Export \(color) alone · " + family.title)
                }
            }
            require(parsed.rootElement()?.localName == "svg" && source.contains("<path") &&
                    !source.contains("<image") && !source.contains("nan"), "Vector SVG · " + family.title)
        }
    } catch { require(false, "Export failed \(error)") }
    let state = studio.document
    var copy = try? Workspace.read(JSONEncoder().encode(state))
    require(copy?.version == Workspace.currentVersion && Family.allCases.allSatisfy { state.board($0) != nil && copy?.board($0) == state.board($0) },
            "Save / reopen all seven boards")
    copy?.family = .boyleC4
    require(copy?.redBars == true && copy?.blueBars == false, "Restore C4 with red only")
    copy?.family = .boyleF4
    require(copy?.redBars == false && copy?.blueBars == true, "Restore F4 with blue only")
    do {
        let files = FileManager.default
        let scratch = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let root = scratch.appendingPathComponent("My tilings", isDirectory: true).resolvingSymlinksInPath()
        let folder = root.appendingPathComponent("Patterns", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: scratch) }
        try checkBoardMigration(in: scratch, require: require)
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
        let original = studio.activeTabID
        try studio.readBoard(children[1])
        require(studio.activeTabID == original && studio.tabItems.count == 1 && studio.tiles.isEmpty &&
                studio.tabItems[0].isDirty && studio.recent == [file.resolvingSymlinksInPath()],
                "Opening an open file preserves unsaved edits and deduplicates Recents")
        studio.revertToSaved()
        require(studio.document == state && !studio.tabItems[0].isDirty, "Revert to the saved workspace")
        studio.undo()
        require(studio.tiles.isEmpty && studio.tabItems[0].isDirty, "Undo reload in its own tab")
        studio.redo()
        require(studio.lastBoard?.path == children[1].path, "Current file highlighted in folder")
        let leaf = try BoardFolder.children(children[0])
        try studio.readBoard(leaf[0])
        let second = studio.activeTabID
        require(studio.document == pattern && studio.recent.count == 2 && !studio.canUndo && second != original,
                "Open a nested file in a fresh tab with independent history")
        snapshot("boards")
        studio.toggleBoards()
        studio.choose(.thin)
        studio.rotate(1)
        let turn = studio.turn
        studio.selection = 2
        canvas.zoom(by: 1.6, around: CGPoint(x: 82, y: 77))
        let zoomed = canvas.viewport
        studio.showAnalysis(true)
        studio.newTab()
        let third = studio.activeTabID
        require(studio.tiles.isEmpty && studio.family == pattern.family && studio.lastBoard == nil &&
                !studio.analysisEnabled && studio.selection == nil && !studio.canUndo &&
                studio.tabItems.map(\.title) == ["Rosette", "Cartwheel", "Untitled"], "New blank tab in same family")
        studio.start(.rosette)
        studio.remove(0)
        studio.undo()
        let other = studio.document
        key("\t", code: 48, flags: .control)
        require(studio.activeTabID == original && studio.document == state && studio.lastBoard == file.resolvingSymlinksInPath(),
                "Control-Tab wraps and restores the file and folder highlight")
        key("\t", code: 48, flags: [.control, .shift])
        require(studio.activeTabID == third && studio.document == other && studio.canRedo, "Control-Shift-Tab wraps back")
        studio.redo()
        require(studio.tiles.count + 1 == other.tiles.count, "Redo stays with the edited board")
        try studio.readBoard(nested)
        require(studio.activeTabID == second && studio.tabItems.count == 3 && studio.document == pattern &&
                studio.analysisEnabled && studio.brush == .thin && studio.turn == turn && studio.selection == 2 &&
                canvas.viewport == zoomed && canvas.preview == nil && window.firstResponder === canvas,
                "Same-family tab restores zoom, pan, brush, selection, analysis and keyboard focus")
        studio.showAnalysis(false)
        do {
            try studio.saveBoard(file)
            require(false, "Saving over a different open tab should fail")
        } catch {
            let unchanged = try Workspace.read(Data(contentsOf: file))
            require(unchanged == state, "Save As protects files in other tabs")
        }
        snapshot("tabs")
        func label(_ id: UUID, in parent: NSView) -> WorkspaceTabHitView? {
            if let v = parent as? WorkspaceTabHitView, v.tabID == id { return v }
            for child in parent.subviews {
                if let v = label(id, in: child) { return v }
            }
            return nil
        }
        func tabEvent(_ type: NSEvent.EventType, _ label: NSView) -> NSEvent {
            let center = CGPoint(x: label.bounds.midX, y: label.bounds.midY)
            return event(type, canvas.convert(center, from: label))
        }
        guard let source = label(original, in: view), let target = label(third, in: view) else {
            require(false, "Mounted tab labels")
            return
        }
        let hit = tabEvent(.leftMouseDown, source).locationInWindow
        require(view.hitTest(view.superview?.convert(hit, from: nil) ?? hit) === source, "Tab label receives mouse hits")
        let dragTo = tabEvent(.leftMouseDragged, target)
        let release = tabEvent(.leftMouseUp, target)
        source.mouseDown(with: tabEvent(.leftMouseDown, source))
        source.mouseDragged(with: dragTo)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        require(studio.tabItems.map(\.id) == [original, second, third], "Drag preview leaves tab order unchanged")
        source.mouseUp(with: release)
        require(studio.tabItems.map(\.id) == [second, third, original] && studio.activeTabID == second &&
                studio.document == pattern, "Dragging across two tabs preserves the active workspace")
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        target.mouseDown(with: tabEvent(.leftMouseDown, target))
        target.mouseUp(with: tabEvent(.leftMouseUp, target))
        require(studio.activeTabID == third, "Click a reordered tab")
        key("\t", code: 48, flags: .control)
        require(studio.activeTabID == original, "Cycle follows the new tab order")
        func duplicateFromMenu(_ id: UUID) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            guard let title = label(id, in: view),
                  let menu = title.menu(for: tabEvent(.rightMouseDown, title)),
                  let item = menu.item(withTitle: "Duplicate Tab") else {
                require(false, "Duplicate Tab in the right-click menu")
                return
            }
            menu.performActionForItem(at: menu.index(of: item))
        }
        duplicateFromMenu(second)
        let branch = studio.activeTabID
        require(studio.tabItems.map(\.id) == [second, branch, third, original] &&
                studio.tabItems[1].title == "Cartwheel copy" && studio.lastBoard == nil &&
                studio.tabItems[1].isDirty && studio.document == pattern && canvas.viewport == zoomed &&
                studio.selection == 2 && !studio.canUndo && !studio.canRedo,
                "Right-click an inactive tab to duplicate its workspace and view beside it")
        studio.remove(0)
        studio.undo()
        require(studio.document == pattern && !studio.canUndo, "Undo in a copy stops at the branch point")
        studio.redo()
        let separate = root.appendingPathComponent("Alternative.json")
        try studio.saveBoard(separate)
        let diskOriginal = try Workspace.read(Data(contentsOf: nested))
        let diskBranch = try Workspace.read(Data(contentsOf: separate))
        studio.selectTab(second)
        require(studio.document == pattern && diskOriginal == pattern && !studio.canUndo &&
                diskBranch.tiles == Array(pattern.tiles.dropFirst()) && studio.lastBoard == nested.resolvingSymlinksInPath(),
                "Editing and saving the duplicate leaves the original tab and file intact")
        studio.selectTab(original)
        studio.closeTab(branch)
        studio.closeTab(second)
        require(studio.activeTabID == original && studio.tabItems.count == 2, "Close an inactive tab")
        studio.closeTab(original)
        require(studio.activeTabID == third && studio.canUndo, "Closing the active tab selects its neighbor")
        let bad = root.appendingPathComponent("Malformed.json")
        try Data("{}".utf8).write(to: bad)
        do {
            try studio.readBoard(bad)
            require(false, "Invalid file should fail")
        } catch {
            require(studio.activeTabID == third && studio.tabItems.count == 1, "Invalid file leaves tabs intact")
        }

        for _ in 1...12 { studio.newTab() }
        let lastTab = studio.activeTabID
        func tabVisible(_ id: UUID) -> Bool {
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
            guard let title = label(id, in: view) else { return false }
            return title.visibleRect.width >= title.bounds.width - 2 && title.bounds.width > 30
        }
        require(tabVisible(lastTab), "Overflow reveals the new tab")
        let longName = "Socolar dodecapod boundary experiment three"
        try studio.saveBoard(root.appendingPathComponent(longName + ".json"))
        require(tabVisible(lastTab), "A renamed active tab stays fully visible in overflow")
        let expandedWidth = label(lastTab, in: view)?.bounds.width ?? 0
        require(expandedWidth > 216, "The active tab gives a long filename more room")
        let forward = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .control,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\t", charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48)!
        require(canvas.performKeyEquivalent(with: forward) && studio.activeTabID == third && tabVisible(third),
                "Keyboard cycling reveals the first tab after wrapping")
        require((label(lastTab, in: view)?.bounds.width ?? expandedWidth) < expandedWidth,
                "Long names give back the extra width when inactive")
        studio.cycleTab(-1)
        require(studio.activeTabID == lastTab && tabVisible(lastTab), "Cycling back reveals the expanded long name")
        studio.cycleTab(1)
        studio.newTab()
        let sheetTab = studio.activeTabID
        studio.holesVisible = true
        studio.cycleTab(-1)
        studio.newTab()
        studio.holesVisible = false
        require(studio.activeTabID == sheetTab && studio.tabCount == 14, "Sheets keep their workspace while computing")
        for item in studio.tabItems.dropFirst() { studio.closeTab(item.id) }
        require(studio.tabCount == 1 && studio.activeTabID == third, "Closing overflow tabs returns to the remaining board")

        studio.remove(0)
        studio.selection = 1
        canvas.zoom(by: 1.3)
        let live = studio.document, liveView = canvas.viewport
        duplicateFromMenu(third)
        let firstCopy = studio.activeTabID
        require(studio.document == live && canvas.viewport == liveView && studio.selection == 1 &&
                !studio.canUndo && !studio.canRedo, "Duplicate the active tab with live unsaved edits and zoom")
        studio.remove(1)
        studio.selectTab(third)
        require(studio.document == live && studio.canUndo, "Source edits and undo survive branching")
        duplicateFromMenu(third)
        require(studio.tabItems.map(\.title) == ["Untitled", "Untitled copy 2", "Untitled copy"] &&
                studio.tabItems.last?.id == firstCopy, "Repeated duplicates have independent names and positions")

        // Use a disposable defaults domain so a test never reads or alters real session data.
        let suite = "Penrose.Tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let previous = try JSONEncoder().encode(state)
        defaults.set(previous, forKey: "Penrose.table.v3")
        let saved = Studio(restore: false, tabDefaults: defaults)
        let startingID = saved.activeTabID
        saved.importEarlierSession(onLaunch: true) { alert in
            require(alert.buttons.last?.title == "Later", "Defer a previous session without deleting it")
            return .alertSecondButtonReturn
        }
        saved.importEarlierSession(onLaunch: true) { _ in
            require(false, "Later should not repeat the launch prompt")
            return .alertSecondButtonReturn
        }
        require(saved.activeTabID == startingID && saved.hasEarlierSession && saved.tabCount == 1,
                "A deferred session stays available under File")
        saved.importEarlierSession { _ in .alertFirstButtonReturn }
        require(!saved.hasEarlierSession && saved.tabCount == 2, "Import the session as a new tab once")
        saved.closeTab(startingID)
        let old = saved.activeTabID
        require(saved.document == state && saved.tabItems[0].isDirty, "Import and protect the older autosave")
        saved.newTab()
        saved.switchTo(.boyleC4)
        saved.showPatterns(red: false, blue: true)
        let changed = saved.document
        let newer = saved.activeTabID
        try saved.readBoard(nested)
        saved.moveTab(newer, to: 0)
        saved.selectTab(newer)
        let restored = Studio(restore: false, tabDefaults: defaults)
        require(restored.activeTabID == newer && restored.document == changed && restored.tabItems == saved.tabItems &&
                defaults.data(forKey: "Penrose.table.v3") == previous, "Restore order, selected tab, dirty edits and line settings")
        restored.closeTab(restored.tabItems[2].id)
        let final = Studio(restore: false, tabDefaults: defaults)
        require(final.tabItems.map(\.id) == [newer, old], "Closed tabs stay closed after relaunch")
        final.selectTab(old)
        require(final.document == state, "Older session preserved in its own tab")

        try final.readBoard(nested)
        let diskID = final.activeTabID
        try previous.write(to: nested)
        let refreshed = Studio(restore: false, tabDefaults: defaults)
        require(refreshed.activeTabID == diskID && refreshed.document == state &&
                !refreshed.tabItems[2].isDirty, "Clean tabs reopen the current saved file")
        refreshed.start(nil)
        try JSONEncoder().encode(pattern).write(to: nested)
        let edited = Studio(restore: false, tabDefaults: defaults)
        require(edited.tiles.isEmpty && edited.tabItems[2].isDirty, "Local edits survive external changes")
        edited.revertToSaved()
        require(edited.document == pattern && !edited.tabItems[2].isDirty, "Explicit reload after external changes")
        try files.moveItem(at: nested, to: root.appendingPathComponent("Moved.json"))
        let recovered = Studio(restore: false, tabDefaults: defaults)
        require(recovered.document == pattern && recovered.tabItems[2].isDirty, "Recover a moved file as an unsaved tab")
        recovered.duplicateTab(newer)
        let reopened = Studio(restore: false, tabDefaults: defaults)
        require(reopened.activeTabID == recovered.activeTabID && reopened.activeTabID != newer &&
                reopened.tabItems == recovered.tabItems && reopened.lastBoard == nil &&
                reopened.document == changed && reopened.tabItems[1].isDirty,
                "Restore an unsaved duplicate with its own ID and Boyle line settings")
        let blank = Studio(restore: false)
        let only = blank.activeTabID
        blank.closeTab(only)
        require(blank.tabCount == 1 && blank.activeTabID != only && blank.tiles.isEmpty, "Closing the last tab leaves a blank board")
    } catch { require(false, "Library error \(error)") }
    var invalid = state
    invalid.rhombs = [Tile(.thin), Tile(.thin)]
    let accepted = try? Workspace.read(JSONEncoder().encode(invalid))
    require(accepted == nil, "Refuse overlapping file")
    checkPrecisionWarning(require)
    checkInflation(studio, snapshot: { snapshot($0, sheet: $1) }, require: require)
    checkSelectionTool(studio, canvas, click: click, key: key, event: event,
                       snapshot: { snapshot($0) }, require: require)
    let totalBeforeStamp = studio.preferences.lifetime.total
    checkPatchStamp(studio, canvas, click: click, key: key, event: event,
                    snapshot: { snapshot($0) }, require: require)
    require(studio.preferences.lifetime.total == totalBeforeStamp, "Pastes, rotations and moves add no lifetime placements")
    studio.switchTo(.boyleF4)
    studio.start(Example.choices(.boyleF4)[0])
    studio.selection = nil
    key("i", code: 34)
    require(studio.inspection == nil, "Inspect requires a selection")
    studio.selectedIndices = IndexSet(integersIn: studio.tiles.indices)
    let selected = studio.tiles
    key("i", code: 34)
    require(studio.inspection == selected && selected.count > 1, "I inspects a whole selected patch in board order")
    snapshot("inspect-patch", sheet: true)
    studio.inspection = nil
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    studio.selection = 0
    studio.preferences.controls = Controls(overrides: ["inspect": "j"])
    key("j", code: 38)
    require(studio.inspection == [selected[0]], "Custom Inspect binding opens one tile")
    snapshot("inspect-single", sheet: true)
    studio.inspection = nil
    studio.preferences.resetControls()
    print("All tabletop checks passed.")
    exit(0)
}

// Keep this model separate from the visible check window. No alert should
// steal focus from the user or require an interactive response during tests.
@MainActor private func checkPrecisionWarning(_ require: (Bool, String) -> Void) {
    let studio = Studio(restore: false)
    studio.switchTo(.kites)
    let seed = Tile(.dart), far = Tile(.kite, at: Vertex(1 << 28, 0, 1 << 27, -9))
    studio.edit([seed])
    studio.showAnalysis(true, extrapolating: .all)
    studio.autoComplete = true
    studio.place([far])
    let limit = Date().addingTimeInterval(5)
    while studio.isAutoCompleting && Date() < limit {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    require(studio.showPrecisionWarning && studio.analysis?.precisionWarning?.isEmpty == false &&
            studio.inferredFits.isEmpty && studio.analysis?.canPlace == false,
            "Explain numerical uncertainty and withhold the automatic round")
    studio.showPrecisionWarning = false
    studio.placeForced(all: true)
    studio.continueCompletion()
    studio.showAnalysis(true, extrapolating: .all)
    require(studio.tiles == [seed, far] && !studio.showPrecisionWarning,
            "No forced additions or repeated popup while uncertainty persists")
    studio.showAnalysis(true)
    require(studio.analysis?.precisionWarning == nil && studio.analysis?.canPlace == true,
            "Local-only checks remain available")
    studio.showAnalysis(true, extrapolating: .all)
    require(studio.showPrecisionWarning, "Re-enabling line checks explains the pause")
    studio.undo()
    require(studio.tiles == [seed] && !studio.showPrecisionWarning &&
            studio.analysis?.precisionWarning == nil, "Undo clears outdated precision warnings")
    studio.showAnalysis(false)
}

// Exercise the real warning and commit path with deterministic button responses.
@MainActor private func checkConversionWarnings(_ require: (Bool, String) -> Void) throws {
    let studio = Studio(restore: false)
    studio.switchTo(.boyleC4)
    studio.showPatterns(red: true, blue: false)
    studio.switchTo(.octagonal)
    let previous = studio.document
    let wheel = (0..<8).map { Tile(.octRhomb, turn: $0) }
    studio.edit(wheel)
    studio.set(\.bars, false)
    let original = studio.document
    let request = TransformSheet.Request(studio: studio, steps: 1)
    func current() -> Bool { TransformSheet.Request(studio: studio, steps: 1) == request }
    do {
        _ = try PatchOperation.convert.preview(wheel, strict: request.strict)
        require(false, "Do not offer to repair an incompatible wheel")
    } catch {
        require(studio.document == original && current(), "Incompatible conversion stops without a guessed preview")
    }
    // Exercise the guarded Apply path even when the scientific checker refuses a real conversion.
    let output = PatchOperation.Output(tiles: [Tile(.c4Square)], warning: "Incomplete test patch",
        conversion: .init(source: .octagonal, target: .boyleC4, omitted: [0], shift: .zero(order: 8), partial: true))
    guard let warning = output.warning, !warning.isEmpty else {
        require(false, "Incompatible markings need confirmation even with lines hidden")
        return
    }
    let canceled = output.apply(to: studio, red: false, blue: false, isCurrent: current) { alert in
        require(alert.informativeText.contains(warning) && alert.buttons.map(\.title) == ["Cancel", "Open Copy"]
                && alert.buttons.first?.keyEquivalent == "\r", "Explain the risk and default to Cancel")
        return .alertFirstButtonReturn
    }
    require(!canceled && studio.document == original && current(), "Cancel leaves both boards untouched")
    let modeChanged = output.apply(to: studio, red: true, blue: true, isCurrent: current) { _ in
        studio.set(\.strict, false)
        return .alertSecondButtonReturn
    }
    require(!modeChanged && studio.tiles == wheel && !studio.document.strict, "Mode changes invalidate a pending conversion")
    studio.set(\.strict, true)
    let edited = output.apply(to: studio, red: true, blue: true, isCurrent: current) { _ in
        studio.undo()
        return .alertSecondButtonReturn
    }
    require(!edited && studio.document == previous && studio.canRedo,
            "Cancellation adds no undo step and an edit invalidates the warning")
    studio.redo()
    let refreshed = TransformSheet.Request(studio: studio, steps: 1)
    let reviewed = output
    let sourceID = studio.activeTabID
    let accepted = reviewed.apply(to: studio, red: false, blue: true, isCurrent: {
        TransformSheet.Request(studio: studio, steps: 1) == refreshed
    }) { _ in .alertSecondButtonReturn }
    let destination = studio.document
    require(accepted && destination.tiles == reviewed.tiles && destination.board(.octagonal) == wheel
            && !destination.redBars && destination.blueBars && studio.tabCount == 2 && studio.lastBoard == nil,
            "A partial conversion commits only the reviewed tiles in a detached copy")
    let readback = try Workspace.read(destination.encoded())
    require(readback == destination && readback.currentConversion?.omitted == [0], "Save the conversion support and source")
    studio.edit([])
    require(studio.document.currentConversion == nil, "Editing the target breaks the association")
    studio.undo()
    require(studio.document == destination, "Undo restores the source support")
    studio.undo()
    require(studio.document == original, "Undo restores the source and previous destination")
    studio.redo()
    require(studio.document == destination, "Redo restores the approved conversion")
    studio.undo()

    studio.selectTab(sourceID)
    require(studio.document == original && studio.tabCount == 2, "The original tab stays unchanged")
    studio.edit(AmmannGrid.preservingFit(wheel))
    let verified = try PatchOperation.convert.preview(studio.tiles, strict: true)
    let applied = verified.apply(to: studio, red: true, blue: true, isCurrent: { true }) { _ in
        require(false, "A verified conversion must not open an alert")
        return .alertFirstButtonReturn
    }
    require(applied && studio.tiles == verified.tiles, "Matching markings convert without a warning")

    let whole = try PatchOperation.convert.result([Tile(.thick)])
    let extra = Tile(.kite, at: Vertex(7, 0, 0, 0))
    let complete = try PatchOperation.convert.preview(whole, strict: true)
    let partial = try PatchOperation.convert.preview(whole + [extra], strict: true)
    require(complete.warning == nil && partial.warning != nil && partial.tiles == complete.tiles,
            "Warn when unpaired boundary kites disappear on the return trip")

    // Each marked hole gives exactly the same target as the filled patch.
    // All four surrounding faces are legal, including their vertex contacts.
    let a = Vertex(1, 0, 1, 0), b = Vertex(2, 0, 1, -1)
    let c = Vertex(1, 0, 1, -1), d = Vertex(1, 0, 0, -1)
    let holes: [(PatchOperation, [Tile], Tile)] = [
        (.convert, [Tile(.thick, at: a, turn: 8), Tile(.thick, turn: 9),
                    Tile(.thick, turn: 1), Tile(.thick, at: a, turn: 2)],
         Tile(.thin, at: a, turn: 4)),
        (.convert, [Tile(.dart, at: a, turn: 8), Tile(.kite, at: b, turn: 2),
                    Tile(.dart, at: d), Tile(.kite, at: b, turn: 6)],
         Tile(.kite, at: b, turn: 4)),
        (.scaled, [Tile(.kite, at: b, turn: 4), Tile(.kite, at: b, turn: 2),
                   Tile(.kite, at: c, turn: 3), Tile(.dart, at: a)],
         Tile(.dart, at: a, turn: 8))
    ]
    for (operation, ring, missing) in holes {
        let name = "\(operation) across a missing \(missing.kind)"
        let open = try operation.preview(ring, strict: true)
        let closed = try operation.preview(ring + [missing], strict: true)
        require(Patch(ring).check(missing) == .legal && HoleSolver.holes(in: ring).count == 1 &&
                HoleSolver.holes(in: open.tiles).isEmpty && Set(open.tiles) == Set(closed.tiles), name)
        require(open.warning?.contains("hole") == true && closed.warning == nil, "Confirm " + name)
        let reversed = try operation.preview(ring.reversed(), strict: false)
        require(reversed.warning == open.warning && Set(reversed.tiles) == Set(open.tiles),
                "Order and Defect mode preserve the warning for " + name)
        studio.switchTo(missing.kind.family)
        studio.edit(ring)
        let start = studio.document
        let used = open.apply(to: studio, red: true, blue: true, isCurrent: { true }) { alert in
            require(alert.buttons.first?.keyEquivalent == "\r", "Cancel is the default for " + name)
            return .alertFirstButtonReturn
        }
        require(!used && studio.document == start, "Cancel leaves both boards intact for " + name)
    }

    let meeting = try PatchOperation.convert.preview([Tile(.thick, turn: 1),
        Tile(.thick, at: Vertex(1, 0, 1, 0), turn: 8)], strict: true)
    require(meeting.warning == nil && meeting.note?.contains("2 to 1") == true,
            "Disclose a new point contact without rejecting the marked completion")
    let outer = try PatchOperation.convert.preview([Tile(.thick), Tile(.thick, turn: 2)], strict: true)
    let lone = try PatchOperation.convert.preview([Tile(.dart)], strict: true)
    require(outer.warning == nil && outer.note?.contains("one thin rhomb") == true &&
            lone.warning == nil && lone.note?.contains("2 kites") == true,
            "Describe ordinary outer rim completions without a confirmation alert")
}
#endif
