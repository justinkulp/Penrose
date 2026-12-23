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
    func key(_ text: String, code: UInt16) {
        canvas.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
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

        let previous = studio.preferences.cheerMode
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
        studio.preferences.cheerMode = .on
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
        studio.preferences.cheerMode = .off
        require(!decorated(.thick) && !decorated(.thin), "Hide seasonal artwork")
        studio.preferences.cheerMode = previous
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
    // Literal legacy input guards against a coordinated encoder/decoder change.
    let legacy = #"{"version":2,"family":"octagonal","rhombs":[],"kites":[],"octagonal":[],"strict":true,"marks":false,"bars":true}"#
    let v2 = try? Workspace.read(Data(legacy.utf8))
    require(v2?.family == .octagonal && v2?.bars == true && v2?.marks == false && v2?.boyleC4 == nil,
            "Read five-board files without adding new families on open")
    let old = try? Workspace.read(JSONEncoder().encode(studio.document))
    require(old?.version == 1 && old?.octagonal == nil, "Older P2/P3 documents stay readable")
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
            require(shows(true, true) && studio.displayedGrid == nil, "Two local patterns · " + family.title)
            studio.set(\.redBars, false)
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
                studio.set(\.marks, previousMarks)
            }
            key("a", code: 0)
            require(shows(true, true), "Show both patterns with A")
            studio.set(\.blueBars, false)
            require(shows(true, false), "Red only · " + family.title)
            studio.set(\.blueBars, true)
            require(studio.tiles == sample, "Changing patterns preserves the patch")
        } else {
            studio.set(\.bars, true)
        }
        let usesA1 = family == .octagonal || family == .socolar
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
            require(restored?.version == 2 && restored?.refined == false && studio.displayedGrid == nil,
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
        let numberKeys: [UInt16] = [18, 19, 20, 21, 23, 22]
        for (i, kind) in family.kinds.enumerated() {
            studio.start(nil)
            key(String(i + 1), code: numberKeys[i])
            require(studio.brush == kind, "Choose \(kind.title) with \(i + 1)")
            require(studio.canFlip == kind.canMirror && !studio.isFlipped, "Initial face of " + kind.title)
            if kind.canMirror { studio.flip() }
            let center = canvas.viewPoint(.zero)
            click(center)
            guard let tile = studio.tiles.first else { require(false, "Missing tile"); return }
            require(tile.origin == .zero(order: family.order) && length(point(tile) - center) < 1,
                    "Drop " + kind.title)
            require(tile.mirrored == kind.canMirror, "Brush face retained for " + kind.title)
            if kind.canMirror {
                click(point(tile))
                studio.flip()
                require(studio.selected?.mirrored == false && studio.selected?.vertices == tile.vertices,
                        "Flip selected markings in place · " + kind.title)
                studio.undo()
                require(studio.tiles == [tile], "Undo flip")
                studio.redo()
                require(studio.tiles.first?.mirrored == false, "Redo flip")
                studio.undo()
                studio.choose(kind) // Drag with the opposite face active on the brush.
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
            if family.isBoyle {
                let redID = "id=\"ammann-red\"", blueID = "id=\"ammann-blue\""
                require(source.contains(redID) && source.contains(blueID), "Export both patterns · " + family.title)
                var style = TileStyle()
                style.setBarColor(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), red: true)
                style.setBarColor(NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1), red: false)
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
    require(copy?.version == 3 && Family.allCases.allSatisfy { state.board($0) != nil && copy?.board($0) == state.board($0) },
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
