import AppKit
import SwiftUI
import PenroseCore

struct CanvasHost: NSViewRepresentable {
    let studio: Studio
    func makeNSView(context: Context) -> TableView { TableView(studio) }
    func updateNSView(_ view: TableView, context: Context) { view.needsDisplay = true }
}

@MainActor final class TableView: NSView {
    private let studio: Studio
    private(set) var scale: CGFloat = 100
    private var focus: CGPoint = .zero
    private var angle: CGFloat { studio.family.angle }
    private var automaticFit = true
    private var track: NSTrackingArea?
    private var space = false
    private var holdingOption = false
    private var pointer: CGPoint?
    private var press: CGPoint?
    private var lifted: Int?
    private var panning = false
    private var moving: Move?
    private var hoverIndex: Int?
    private(set) var preview: Preview?
    private var verdict: Verdict = .legal
    private var previewLines: (tile: Tile, index: Int?, board: [[AmmannGrid.Segment]], ghost: [AmmannGrid.Segment])?
    private var liftedLines: [[AmmannGrid.Segment]]?

    private struct Move {
        var index: Int
        var turn: Int
        let offset: CGPoint
        let rest: [Tile]
        let patch: Patch
    }

    init(_ studio: Studio) {
        self.studio = studio
        super.init(frame: .zero)
        studio.canvas = self
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Penrose tiling canvas")
    }
    required init?(coder: NSCoder) { fatalError("Programmatic canvas") }
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.acceptsMouseMovedEvents = true
        window?.makeFirstResponder(self)
    }

    override func updateTrackingAreas() {
        if let track { removeTrackingArea(track) }
        let area = NSTrackingArea(rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .inVisibleRect, .activeInKeyWindow],
            owner: self, userInfo: nil)
        addTrackingArea(area)
        track = area
        super.updateTrackingAreas()
    }

    // Rotate the display by 18° to put the fivefold axis upright. The
    // same affine transform governs hit testing, snapping, drawing and zoom.
    private var midpoint: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }
    private var turn: CGAffineTransform { CGAffineTransform(rotationAngle: angle) }
    func viewPoint(_ p: CGPoint) -> CGPoint { midpoint + (p.applying(turn) - focus) * scale }
    func world(_ p: CGPoint) -> CGPoint { ((p - midpoint) * (1 / scale) + focus).applying(turn.inverted()) }
    private func location(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if automaticFit && newSize.width > 0 && newSize.height > 0 { fit() }
    }

    func fit() {
        automaticFit = true
        var box = CGRect.null
        for tile in studio.tiles { for v in tile.vertices {
            box = box.union(CGRect(origin: v.point.applying(turn), size: .zero))
        } }
        if box.isNull {
            focus = .zero
            scale = 100
        } else {
            focus = CGPoint(x: box.midX, y: box.midY)
            scale = min(164, max(0.001, min(bounds.width * 0.83 / box.width, bounds.height * 0.82 / box.height)))
        }
        updateScale()
    }

    func zoom(by factor: CGFloat, around anchor: CGPoint? = nil) {
        automaticFit = false
        let cursor = (anchor ?? midpoint) - midpoint
        let newScale = max(6, min(scale * factor, 460))
        focus = focus + cursor * (1 / scale - 1 / newScale)
        scale = newScale
        updateScale()
    }

    private func updateScale() {
        preview = nil
        needsDisplay = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.studio.zoom = Int(self.scale.rounded())
        }
    }

    private func pan(_ delta: CGPoint) {
        automaticFit = false
        focus = focus - delta * (1 / scale)
        preview = nil
        needsDisplay = true
    }

    private var table: Patch { moving?.patch ?? studio.patch }
    private var allowed: Bool {
        verdict == .legal || (verdict == .mismatch && !studio.document.strict)
    }

    private func status(_ text: String = "", error: Bool = false) {
        if studio.hint != text { studio.hint = text }
        if studio.hintIsError != error { studio.hintIsError = error }
    }

    func resetInput() {
        preview = nil
        press = nil
        pointer = nil
        lifted = nil
        moving = nil
        previewLines = nil
        liftedLines = nil
        hoverIndex = nil
        panning = false
        space = false
        status()
        needsDisplay = true
        window?.makeFirstResponder(self)
    }

    func refreshBrush() {
        if let pointer { hover(pointer) }
        needsDisplay = true
        window?.makeFirstResponder(self)
    }

    private func index(at p: CGPoint) -> Int? {
        studio.tiles.lastIndex { tile in length(tile.origin.point - p) < 2.1 && tile.path.contains(p) }
    }

    private func hover(_ at: CGPoint, preserve: Bool = false) {
        let previous = preview
        pointer = at
        preview = nil
        hoverIndex = nil
        let p = world(at)
        defer { needsDisplay = true }
        if panning || space || studio.tool == .pan {
            status("Drag to pan  ·  Pinch or scroll to zoom")
            return
        }
        if moving == nil {
            let hit = index(at: p)
            if studio.tool == .erase {
                hoverIndex = hit
                status("Click a tile to remove it")
                return
            }
            if let hit, !table.boundary.contains(where: { $0.distance(to: p) * scale < 3 }) {
                hoverIndex = hit
                status("Drag to move  ·  Click to select  ·  Right-click to inspect")
                return
            }
        }
        let kind = moving.map { studio.tiles[$0.index].kind } ?? studio.brush
        let center = p + (moving?.offset ?? .zero)
        // A dart's center is very near its notch. Dropping onto a tile
        // should reject the move, not jump to a different adjacent slot.
        let overTile = moving?.rest.contains { length($0.origin.point - center) < 2.1 && $0.path.contains(center) } ?? false
        var proposal = Preview(point: center, scale: scale, patch: table,
                               kind: kind, turn: moving?.turn ?? studio.turn,
                               strict: studio.document.strict, dragging: moving != nil,
                               free: holdingOption || overTile)
        if preserve, proposal.edge == previous?.edge, let tile = previous?.tile,
           let i = proposal.choices.firstIndex(of: tile) {
            proposal.index = i
        }
        preview = proposal
        describe()
    }

    // A new contact can resolve an ambiguous phase. Preview the same
    // connected patch, in the same order, as a click would commit.
    private func fitPreview(_ tile: Tile) {
        let index = moving?.index
        if previewLines?.tile == tile && previewLines?.index == index { return }
        var patch = studio.tiles
        if let index { patch[index] = tile } else { patch.append(tile) }
        var pieces = AmmannGrid(patch).segments
        let ghost = pieces.remove(at: index ?? (pieces.count - 1))
        previewLines = (tile, index, pieces, ghost)
    }

    private func visibleGrid() -> [[AmmannGrid.Segment]]? {
        guard studio.document.bars && studio.document.refined else { return nil }
        if let proposal = preview, proposal.edge != nil, let tile = proposal.tile, allowed {
            fitPreview(tile)
            if let lines = previewLines, !lines.ghost.isEmpty { return lines.board }
        }
        guard let moving else { return studio.displayedGrid?.segments }
        if liftedLines == nil { liftedLines = AmmannGrid(moving.rest).segments }
        return liftedLines
    }

    private func describe() {
        guard let proposal = preview, let tile = proposal.tile else {
            verdict = .blocked
            status("No tile fits this edge", error: true)
            return
        }
        let cycleKeys = studio.preferences.scrollToCycle ? "Scroll or Tab" : "Tab"
        verdict = table.check(tile)
        if verdict == .blocked {
            status("Overlap or partial edge  ·  Move to a clear spot", error: true)
        } else if verdict == .mismatch {
            status(allowed ? "Local mismatch  ·  Click to place  ·  \(cycleKeys)" : "Incompatible in Strict mode", error: true)
        } else if proposal.edge != nil {
            if studio.document.bars && studio.document.refined {
                fitPreview(tile)
                if previewLines?.ghost.isEmpty == true {
                    status("Local fit  ·  No common Ammann grid", error: true)
                    return
                }
            }
            let n = proposal.choices.count
            if n == 1 {
                status("\(tile.kind.title)  ·  Only local fit")
            } else if studio.document.strict {
                let names = choiceLabels(proposal).joined(separator: " or ")
                status("\(names)  ·  \(cycleKeys) to switch")
            } else {
                status("\(tile.kind.title)  ·  \(proposal.index + 1) of \(n)  ·  \(cycleKeys) to cycle")
            }
        } else if studio.selected != nil && moving == nil {
            status("R rotates selected tile  ·  Esc clears selection")
        } else if moving != nil {
            status("Release to drop  ·  R to rotate  ·  Esc to cancel")
        } else {
            status("Click to place  ·  R to rotate  ·  Hold ⌥ for free placement")
        }
    }

    func cycle(_ step: Int) {
        guard preview?.edge != nil else { return }
        preview?.cycle(step)
        describe()
        needsDisplay = true
    }

    @discardableResult
    func rotateActive(_ step: Int) -> Bool {
        if let move = moving {
            moving?.turn = (move.turn + step + studio.family.order) % studio.family.order
            refreshBrush()
            return true
        }
        if let i = studio.selection, let tile = studio.selected {
            var rest = studio.tiles
            rest.remove(at: i)
            let rotated = tile.spun(step)
            let v = Patch(rest).check(rotated)
            guard v == .legal || (v == .mismatch && !studio.document.strict) else {
                status("No room to rotate  ·  Drag the tile clear first", error: true)
                return true
            }
            rest.insert(rotated, at: i)
            studio.edit(rest)
            studio.selection = i
            return true
        }
        if preview?.edge != nil {
            cycle(step)
            return true
        }
        return false
    }

    override func mouseMoved(with event: NSEvent) {
        holdingOption = event.modifierFlags.contains(.option)
        hover(location(event), preserve: true)
    }

    override func mouseExited(with event: NSEvent) {
        if press == nil {
            pointer = nil
            hoverIndex = nil
            preview = nil
            status()
            needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        window?.makeFirstResponder(self)
        let p = location(event)
        holdingOption = event.modifierFlags.contains(.option)
        hover(p, preserve: true)
        press = p
        panning = space || studio.tool == .pan
        if !panning { lifted = hoverIndex }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = press else { return }
        let p = location(event)
        if panning {
            pan(p - start)
            press = p
        } else if studio.tool == .place {
            if moving == nil, let i = lifted {
                guard length(p - start) >= 3 else { return }
                var rest = studio.tiles
                let tile = rest.remove(at: i)
                moving = Move(index: i, turn: tile.turn, offset: tile.center - world(start),
                              rest: rest, patch: Patch(rest))
                studio.selection = nil
            }
            hover(p, preserve: true)
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = press else { return }
        let p = location(event)
        defer {
            lifted = nil
            press = nil
            moving = nil
            liftedLines = nil
            panning = false
            needsDisplay = true
        }
        if panning { return }
        guard bounds.contains(p) else {
            preview = nil
            status()
            return
        }
        if studio.tool == .erase {
            if let i = lifted, i == index(at: world(p)) { studio.remove(i) }
            return
        }
        if moving == nil, let i = lifted {
            studio.selection = i == studio.selection ? nil : i
            preview = nil
            status()
            return
        }
        if moving != nil || length(p - start) > 1 { hover(p, preserve: true) }
        guard let tile = preview?.tile, allowed else {
            if moving != nil { preview = nil; status("Move cancelled  ·  Tile returned", error: true) }
            return
        }
        var tiles = studio.tiles
        if let i = moving?.index {
            tiles[i] = tile
        } else if tiles.isEmpty {
            // Make the first freely placed tile define the coordinate origin.
            // Translate the camera with it so the drop stays under the cursor.
            focus = focus - tile.origin.point.applying(turn)
            automaticFit = false
            tiles.append(Tile(tile.kind, turn: tile.turn))
        } else {
            tiles.append(tile)
        }
        studio.edit(tiles)
        preview = nil
        status()
    }

    override func scrollWheel(with event: NSEvent) {
        scroll(at: location(event), delta: CGPoint(x: event.scrollingDeltaX, y: event.scrollingDeltaY),
               precise: event.hasPreciseScrollingDeltas, phase: event.phase,
               momentum: event.momentumPhase, flags: event.modifierFlags, time: event.timestamp)
    }

    // Bind a two-finger gesture to its initial action. In particular, lifting
    // the fingers after cycling must never pan the board or change the choice.
    private enum ScrollTarget {
        case undecided, viewport, fits(PenroseCore.Edge)
    }
    private var scrollTarget = ScrollTarget.undecided
    private var travel: CGFloat = 0
    private var lastScroll: TimeInterval = 0
    private var lastStep: TimeInterval = 0

    func scroll(at point: CGPoint, delta: CGPoint, precise: Bool,
                phase: NSEvent.Phase = [], momentum: NSEvent.Phase = [],
                flags: NSEvent.ModifierFlags = [], time: TimeInterval) {
        if !momentum.isEmpty {
            if case .fits = scrollTarget { return }
        } else {
            let newGesture = phase.contains(.began) || phase.contains(.mayBegin)
            if !precise || newGesture || (phase.isEmpty && time - lastScroll > 0.18) {
                scrollTarget = .undecided
                travel = 0
                lastStep = 0
            }
            lastScroll = time
        }
        guard delta != .zero, !phase.contains(.cancelled) else { return }

        if case .undecided = scrollTarget {
            if studio.preferences.scrollToCycle, momentum.isEmpty, studio.tool == .place, press == nil, !space,
               flags.intersection([.command, .option]).isEmpty,
               abs(delta.y) >= abs(delta.x), let edge = preview?.edge,
               let pointer, length(point - pointer) < 4,
               (preview?.choices.count ?? 0) > 1 {
                scrollTarget = .fits(edge)
            } else {
                scrollTarget = .viewport
            }
        }
        if case let .fits(edge) = scrollTarget {
            guard preview?.edge == edge, delta.y != 0 else { return }
            if precise {
                if travel * delta.y < 0 { travel = 0 }
                travel += delta.y
                let threshold: CGFloat = lastStep == 0 ? 7 : 42
                guard abs(travel) >= threshold, time - lastStep >= 0.13 else { return }
                lastStep = time
                travel = 0
            }
            cycle(delta.y < 0 ? 1 : -1)
            return
        }

        if precise && !flags.contains(.command) {
            pan(CGPoint(x: delta.x, y: -delta.y))
        } else {
            zoom(by: exp(delta.y * (precise ? 0.008 : 0.085)), around: point)
        }
        status()
    }

    override func magnify(with event: NSEvent) {
        zoom(by: max(0.25, 1 + event.magnification), around: location(event))
        status()
    }

    override func flagsChanged(with event: NSEvent) {
        let option = event.modifierFlags.contains(.option)
        guard holdingOption != option else { return }
        holdingOption = option
        if let pointer { hover(pointer) }
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        let step = event.modifierFlags.contains(.shift) ? -1 : 1
        switch event.keyCode {
        case 49:
            space = true
            preview = nil
            needsDisplay = true
        case 48: cycle(step)
        case 51, 117: studio.remove(studio.selection)
        case 53:
            resetInput()
            studio.use(.place)
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "1": studio.choose(studio.family.kinds[0])
            case "2": studio.choose(studio.family.kinds[1])
            case "3": if studio.family.kinds.count > 2 { studio.choose(studio.family.kinds[2]) }
            case "r": studio.rotate(step)
            case "p": studio.use(.place)
            case "e": studio.use(.erase)
            case "h": studio.use(.pan)
            case "a": studio.set(\.bars, !studio.document.bars)
            case "m": studio.set(\.marks, !studio.document.marks)
            case "f": fit()
            case "i": inspect()
            case "+", "=": zoom(by: 1.2)
            case "-": zoom(by: 1 / 1.2)
            case "?", "/": studio.helpVisible = true
            default: super.keyDown(with: event)
            }
        }
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == 49 {
            space = false
            status()
        } else { super.keyUp(with: event) }
    }

    override func rightMouseDown(with event: NSEvent) {
        let i = index(at: world(location(event)))
        resetInput()
        studio.selection = i
        let menu = NSMenu()
        func item(_ title: String, _ action: Selector) {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            entry.target = self
        }
        if let i {
            item("Inspect \(studio.tiles[i].kind.title)…", #selector(inspect))
            menu.addItem(.separator())
            item("Rotate Left \(studio.family.degrees)°", #selector(left))
            item("Rotate Right \(studio.family.degrees)°", #selector(right))
            menu.addItem(.separator())
            item("Remove Tile", #selector(removeTile))
        } else {
            item("Fit All Tiles", #selector(fitAll))
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    @objc private func left() { rotateActive(1) }
    @objc private func right() { rotateActive(-1) }
    @objc private func removeTile() { studio.remove(studio.selection) }
    @objc private func inspect() { studio.inspection = studio.selected }
    @objc private func fitAll() { fit() }

    // Name the fits right at the cursor. The pill slides to the other side
    // of the edge when necessary to keep the preview visible.
    private func choiceLabels(_ proposal: Preview) -> [String] {
        proposal.choices.map { tile in
            let repeated = proposal.choices.filter { $0.kind == tile.kind }.count > 1
            return tile.kind.title + (repeated ? " \(tile.turn * studio.family.degrees)°" : "")
        }
    }

    private func drawChoices(at p: CGPoint, _ proposal: Preview) {
        let labels: [String]
        if let tile = proposal.tile {
            labels = studio.document.strict ? choiceLabels(proposal) :
                ["\(tile.kind.title)   \(proposal.index + 1) / \(proposal.choices.count)"]
        } else {
            labels = ["No fit"]
        }
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let widths = labels.map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) + 18 }
        let w = widths.reduce(6, +)
        let center = proposal.tile.map { viewPoint($0.center) } ?? p
        let x = max(6, min(bounds.width - w - 6, p.x - w/2))
        var y = center.y >= p.y ? p.y - 51 : p.y + 21
        if y < 5 || y + 31 > bounds.height - 5 { y = center.y >= p.y ? p.y + 21 : p.y - 51 }
        let box = CGRect(x: x, y: y, width: w, height: 30)
        let ink = NSColor(srgbRed: 0.08, green: 0.18, blue: 0.21, alpha: 1)
        (verdict == .legal ? ink : NSColor.systemRed).setFill()
        NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9).fill()
        var start = x + 3
        for (i, label) in labels.enumerated() {
            let rect = CGRect(x: start, y: y + 3, width: widths[i], height: 24)
            let highlighted = verdict == .legal && (i == proposal.index || labels.count == 1)
            if highlighted, let tile = proposal.tile {
                studio.preferences.style.color(tile.kind).setFill()
                NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            }
            (label as NSString).draw(at: CGPoint(x: start + 9, y: y + 7.5),
                withAttributes: [.font: font, .foregroundColor: highlighted ? ink : NSColor.white])
            start += widths[i]
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        let paper = NSColor(srgbRed: 249/255, green: 248/255, blue: 244/255, alpha: 1)
        c.setFillColor(paper.cgColor)
        c.fill(bounds)
        let anchor = viewPoint(.zero)
        let grid: CGFloat = 24
        c.setFillColor(NSColor(srgbRed: 0.38, green: 0.40, blue: 0.39, alpha: 0.19).cgColor)
        if studio.preferences.dots {
            for x in stride(from: anchor.x.truncatingRemainder(dividingBy: grid), through: bounds.width, by: grid) {
                for y in stride(from: anchor.y.truncatingRemainder(dividingBy: grid), through: bounds.height, by: grid) {
                    c.fillEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                }
            }
        }
        c.saveGState()
        defer {
            c.restoreGState()
            if let pointer, let preview, preview.edge != nil, moving == nil {
                drawChoices(at: pointer, preview)
            }
        }
        c.translateBy(x: anchor.x, y: anchor.y)
        c.scaleBy(x: scale, y: scale)
        c.rotate(by: angle)
        let visible = moving?.rest ?? studio.tiles
        let flags = studio.document
        let lines = visibleGrid()
        TileArt.draw(visible, in: c, scale: scale, marks: flags.marks, bars: flags.bars,
                     style: studio.preferences.style, refined: flags.refined, grid: lines)
        let red = NSColor(srgbRed: 0.84, green: 0.17, blue: 0.20, alpha: 1)
        let good = NSColor(srgbRed: 0.00, green: 0.38, blue: 0.37, alpha: 1)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        func outline(_ tile: Tile, color: NSColor, width: CGFloat) {
            c.setStrokeColor(color.cgColor)
            c.setLineWidth(width / scale)
            c.addPath(tile.path)
            c.strokePath()
        }
        func line(_ edge: PenroseCore.Edge, color: NSColor) {
            c.setStrokeColor(color.cgColor)
            c.setLineWidth(3.8 / scale)
            c.move(to: edge.a.point)
            c.addLine(to: edge.b.point)
            c.strokePath()
        }
        if let analysis = studio.analysis, moving == nil {
            func badge(_ edge: PenroseCore.Edge, _ blocked: Bool) {
                let color = blocked ? red : good
                line(edge, color: color)
                let p = (edge.a.point + edge.b.point) * 0.5
                let r = min(6.6 / scale, 0.115)
                if scale < 18 { return }
                let disc = CGRect(x: p.x-r, y: p.y-r, width: r*2, height: r*2)
                c.setFillColor(color.cgColor)
                c.fillEllipse(in: disc)
                c.setLineWidth(1.15 / scale)
                c.setStrokeColor(NSColor.white.cgColor)
                c.strokeEllipse(in: disc)
                c.saveGState()
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: (blocked ? .pi / 4 : 0) - angle)
                c.strokeLineSegments(between: [CGPoint(x: -r/2, y: 0), CGPoint(x: r/2, y: 0),
                                              CGPoint(x: 0, y: -r/2), CGPoint(x: 0, y: r/2)])
                c.restoreGState()
            }
            analysis.forcedEdges.forEach { badge($0, false) }
            analysis.blockedEdges.forEach { badge($0, true) }
        }
        if let tile = studio.selected {
            outline(tile, color: .white, width: 5)
            outline(tile, color: good, width: 3)
        }
        if studio.tool == .erase, let i = hoverIndex, studio.tiles.indices.contains(i) {
            outline(studio.tiles[i], color: red, width: 4)
        }
        if let proposal = preview {
            if let tile = proposal.tile {
                c.saveGState()
                c.setAlpha(allowed ? 0.56 : 0.26)
                c.beginTransparencyLayer(auxiliaryInfo: nil)
                let ghost = lines != nil && proposal.edge != nil ? [allowed ? (previewLines?.ghost ?? []) : []] : nil
                TileArt.draw([tile], in: c, scale: scale, marks: flags.marks, bars: flags.bars,
                             style: studio.preferences.style, refined: flags.refined, grid: ghost)
                c.endTransparencyLayer()
                c.restoreGState()
                c.setLineDash(phase: 0, lengths: [5 / scale, 3 / scale])
                outline(tile, color: verdict == .legal ? good : red, width: 1.8)
                c.setLineDash(phase: 0, lengths: [])
            }
            if let edge = proposal.edge { line(edge, color: verdict == .legal ? good : red) }
        }
        for edge in table.mismatchedEdges { line(edge, color: red) }
        c.setFillColor(red.cgColor)
        for vertex in table.mismatchedVertices {
            let r = 5 / scale
            let p = vertex.point
            c.fillEllipse(in: CGRect(x: p.x-r, y: p.y-r, width: r*2, height: r*2))
        }
    }
}
