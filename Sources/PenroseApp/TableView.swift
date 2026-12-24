import AppKit
import SwiftUI
import PenroseCore

struct CanvasHost: NSViewRepresentable {
    let studio: Studio
    func makeNSView(context: Context) -> TableView { TableView(studio) }
    func updateNSView(_ view: TableView, context: Context) { view.needsDisplay = true }
}

@MainActor final class TableView: NSView, NSMenuItemValidation {
    private let studio: Studio
    private(set) var scale: CGFloat = 100
    private var focus: CGPoint = .zero
    private var angle: CGFloat { studio.family.angle }
    private var automaticFit = true
    private var tileBounds: CGRect?
    private var rhombIndex: RhombIndex?
    private lazy var scrollbars = CanvasScrollbars(in: self) { [weak self] delta in
        self?.pan(delta)
        self?.status()
    }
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
    private let clipboard: NSPasteboard
    private var stamp: PatchStamp?
    var isPasting: Bool { stamp != nil }
    private(set) var stampPreview: PatchStamp.Placement?
    private var stampGrid: AmmannGrid?
    private var verdict: Verdict = .legal
    private var previewLines: (tile: Tile, index: Int?, board: [AmmannGrid.Decoration], ghost: AmmannGrid.Decoration)?
    private var liftedLines: [AmmannGrid.Decoration]?

    private struct Move {
        var index: Int
        var turn: Int
        var mirrored: Bool
        let offset: CGPoint
        let rest: [Tile]
        let patch: Patch
    }

    init(_ studio: Studio) {
        self.studio = studio
        clipboard = CommandLine.arguments.contains("--check-ui") ? .withUniqueName() : .general
        rhombIndex = RhombIndex(studio.tiles)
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

    struct Viewport: Equatable {
        let scale: CGFloat
        let focus: CGPoint
        let automaticFit: Bool
        let size: CGSize
    }

    var viewport: Viewport {
        get { Viewport(scale: scale, focus: focus, automaticFit: automaticFit, size: bounds.size) }
        set {
            // Edits can leave a fitted view off-center until the next resize.
            if newValue.automaticFit && newValue.size != bounds.size {
                fit()
                return
            }
            automaticFit = newValue.automaticFit
            scale = newValue.scale
            focus = newValue.focus
            updateScale()
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        guard newSize.width > 0 && newSize.height > 0 else { return }
        if automaticFit { fit() } else { updateScrollbars() }
    }

    // All edits, document changes and undo/redo pass through Studio.apply.
    func boardChanged(fit refit: Bool) {
        tileBounds = nil
        rhombIndex = RhombIndex(studio.tiles)
        lastFrame = nil
        boardImage = nil
        resetInput()
        if refit { fit() } else { updateScrollbars() }
    }

    private var rotatedBounds: CGRect {
        if let tileBounds { return tileBounds }
        var box = CGRect.null
        let rotation = turn
        for tile in studio.tiles {
            for v in tile.vertices {
                box = box.union(CGRect(origin: v.point.applying(rotation), size: .zero))
            }
        }
        tileBounds = box
        return box
    }

    private func updateScrollbars() {
        let box = rotatedBounds
        let content = box.isNull ? CGRect.null : CGRect(
            origin: midpoint + (box.origin - focus) * scale,
            size: CGSize(width: box.width * scale, height: box.height * scale))
        scrollbars.update(bounds: bounds, content: content)
    }

    func fit() {
        automaticFit = true
        let box = rotatedBounds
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
        let newScale = max(0.001, min(scale * factor, 460))
        focus = focus + cursor * (1 / scale - 1 / newScale)
        scale = newScale
        updateScale()
    }

    private func updateScale() {
        updateScrollbars()
        preview = nil
        hoverIndex = nil
        if isPasting, let pointer { hover(pointer) }
        needsDisplay = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let zoom = self.scale < 1 ? 0 : Int(self.scale.rounded())
            if self.studio.zoom != zoom { self.studio.zoom = zoom }
        }
    }

    private func pan(_ delta: CGPoint) {
        if delta != .zero { studio.learned(.pan) }
        automaticFit = false
        focus = focus - delta * (1 / scale)
        updateScrollbars()
        hoverIndex = nil
        preview = nil
        if isPasting, let pointer { hover(pointer) }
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
        stamp = nil
        stampPreview = nil
        stampGrid = nil
        preview = nil
        press = nil
        pointer = nil
        lifted = nil
        moving = nil
        previewLines = nil
        liftedLines = nil
        hoverIndex = nil
        panning = false
        scrollTarget = .undecided
        space = false
        status()
        needsDisplay = true
        window?.makeFirstResponder(self)
    }

    func refreshBrush(preserve: Bool = false) {
        if let pointer { hover(pointer, preserve: preserve) }
        needsDisplay = true
        window?.makeFirstResponder(self)
    }

    private func index(at p: CGPoint) -> Int? {
        let tiles = studio.tiles
        func hit(_ i: Int) -> Bool {
            length(tiles[i].origin.point - p) < 2.1 && tiles[i].path.contains(p)
        }
        if let rhombIndex { return rhombIndex.indices(near: p).last(where: hit) }
        return tiles.indices.last(where: hit)
    }

    private func hover(_ at: CGPoint, preserve: Bool = false) {
        let previous = preview
        pointer = at
        stampPreview = nil
        stampGrid = nil
        preview = nil
        hoverIndex = nil
        let p = world(at)
        defer { needsDisplay = true }
        if scrollbars.contains(at) {
            pointer = nil
            status()
            return
        }
        if panning || space || studio.tool == .pan {
            status("Drag to pan  ·  Pinch or scroll to zoom")
            return
        }
        if let stamp {
            let drop = stamp.placement(at: p, scale: scale, free: holdingOption)
            stampPreview = drop
            verdict = drop.verdict
            if !allowed {
                let reason = verdict == .blocked ? "Overlap or partial edge" : "Incompatible in Strict mode"
                status(reason + "  ·  Q/E to rotate  ·  Esc to cancel", error: true)
            } else {
                let label = drop.tiles.count == 1 ? drop.tiles[0].poseTitle : "\(drop.tiles.count) tiles"
                let detail = verdict == .mismatch ? "Local mismatch" : label
                status(detail + "  ·  Q/E to rotate  ·  Click to paste  ·  Esc to cancel", error: verdict == .mismatch)
                if drop.snapped && studio.document.needsProjection {
                    stampGrid = AmmannGrid(studio.tiles + drop.tiles)
                }
            }
            return
        }
        let center = p + (moving?.offset ?? .zero)
        let nearby = rhombIndex.map { index in
            let tiles = studio.tiles
            return index.indices(near: center).compactMap { i in i == moving?.index ? nil : tiles[i] }
        }
        let local = nearby.map(Patch.init) ?? table
        if moving == nil {
            let hit = index(at: p)
            if studio.tool == .erase {
                hoverIndex = hit
                status("Click a tile to remove it")
                return
            }
            // At tiny scales the three-point hit radius can span many tiles.
            let edges = scale < 3 ? table.boundary : local.boundary
            if let hit, !edges.contains(where: { $0.distance(to: p) * scale < 3 }) {
                hoverIndex = hit
                status("Drag to move  ·  Shift-click to select more  ·  ⌘C to copy")
                return
            }
        }
        let liftedTile = moving.map { studio.tiles[$0.index] }
        // A dart's center is very near its notch. Dropping onto a tile
        // should reject the move, not jump to a different adjacent slot.
        let overTile = moving.map { move in
            (nearby ?? move.rest).contains { length($0.origin.point - center) < 2.1 && $0.path.contains(center) }
        } ?? false
        var proposal = Preview(point: center, scale: scale, patch: local,
                               kind: liftedTile?.kind ?? studio.brush, turn: moving?.turn ?? studio.turn,
                               mirrored: moving?.mirrored ?? studio.brushMirrored,
                               strict: studio.document.strict, dragging: moving != nil,
                               free: holdingOption || overTile)
        if preserve, proposal.edge == previous?.edge, let tile = previous?.tile,
           let i = proposal.choices.firstIndex(of: tile) {
            proposal.index = i
        } else if moving == nil, studio.document.strict, let edge = proposal.edge,
                  let suggested = studio.inferredFits[edge],
                  let i = proposal.choices.firstIndex(of: suggested) {
            // Keep every local choice available for Tab and explicit overrides.
            proposal.index = i
        }
        preview = proposal
        describe(local)
    }

    // A new contact can resolve an ambiguous phase. Preview the same
    // connected patch, in the same order, as a click would commit.
    private func fitPreview(_ tile: Tile) {
        let index = moving?.index
        if previewLines?.tile == tile && previewLines?.index == index { return }
        var patch = studio.tiles
        if let index { patch[index] = tile } else { patch.append(tile) }
        var pieces = AmmannGrid(patch).decorations
        let ghost = pieces.remove(at: index ?? (pieces.count - 1))
        previewLines = (tile, index, pieces, ghost)
    }

    private func visibleGrid() -> [AmmannGrid.Decoration]? {
        guard studio.document.needsProjection else { return nil }
        if let stampGrid { return Array(stampGrid.decorations.prefix(studio.tiles.count)) }
        if let proposal = preview, proposal.edge != nil, let tile = proposal.tile, allowed {
            fitPreview(tile)
            if let lines = previewLines, !lines.ghost.isEmpty { return lines.board }
        }
        guard let moving else { return studio.fittedGrid?.decorations }
        if liftedLines == nil { liftedLines = AmmannGrid(moving.rest).decorations }
        return liftedLines
    }

    private func describe(_ local: Patch? = nil) {
        guard let proposal = preview, let tile = proposal.tile else {
            verdict = .blocked
            status("No tile fits this edge", error: true)
            return
        }
        let cycleKeys = studio.preferences.scrollToCycle ? "Scroll or Tab" : "Tab"
        verdict = (local ?? table).check(tile)
        if moving == nil, allowed, let edge = proposal.edge, let exterior = studio.analysis?.exterior {
            let mismatch = verdict == .mismatch ? "Local mismatch  ·  " : ""
            if exterior.rim.contains(edge) {
                status(mismatch + "Protected hole  ·  Click to place anyway", error: true)
                return
            }
            if exterior.collisionEdges.contains(edge) {
                status(mismatch + "Exterior collision  ·  Click to place anyway", error: true)
                return
            }
        }
        if verdict == .blocked {
            status("Overlap or partial edge  ·  Move to a clear spot", error: true)
        } else if verdict == .mismatch {
            status(allowed ? "Local mismatch  ·  Click to place  ·  \(cycleKeys)" : "Incompatible in Strict mode", error: true)
        } else if proposal.edge != nil {
            if studio.document.needsProjection {
                fitPreview(tile)
                if previewLines?.ghost.isEmpty == true {
                    status("Local fit  ·  No common Ammann grid", error: true)
                    return
                }
            }
            let n = proposal.choices.count
            let tip = studio.needsTip(.cycle) ? "  ·  " + cycleKeys + " to switch" : ""
            if moving == nil, studio.document.strict, let edge = proposal.edge,
               let suggested = studio.inferredFits[edge] {
                if suggested == tile {
                    status(tile.poseTitle + "  ·  Forced by Ammann lines" + tip)
                } else {
                    status("Fits locally but breaks an extended line  ·  Click to place anyway", error: true)
                }
            } else if let moving, tile.kind.canMirror {
                let switched = moving.mirrored != tile.mirrored
                let action = switched ? "Flipped to fit" : tile.poseTitle
                status(action + "  ·  Release to drop" + (n > 1 ? "  ·  Tab to switch" : ""))
            } else if n == 1 {
                status("\(tile.poseTitle)  ·  Only local fit")
            } else if studio.document.strict && n <= 4 {
                let names = choiceLabels(proposal).joined(separator: " or ")
                status(names + tip)
            } else {
                status("\(tile.poseTitle)  ·  \(proposal.index + 1) of \(n)" + tip)
            }
        } else if studio.selected != nil && moving == nil {
            status("\(studio.preferences.rotationKeys) rotates selected tile  ·  Esc clears selection")
        } else if moving != nil {
            status("Release to drop  ·  \(studio.preferences.rotationKeys) to rotate  ·  Esc to cancel")
        } else {
            status("Click to place  ·  \(studio.preferences.rotationKeys) to rotate  ·  Hold ⌥ for free placement")
        }
    }

    func cycle(_ step: Int) {
        guard preview?.edge != nil else { return }
        if (preview?.choices.count ?? 0) > 1 { studio.learned(.cycle) }
        preview?.cycle(step)
        describe()
        needsDisplay = true
    }

    // Keep a drag's requested face separate from the brush. Snapping can
    // still pick the other face if the requested one would break a seam.
    func flipMovingTile() -> Bool {
        guard let move = moving else { return false }
        if studio.tiles[move.index].kind.canMirror {
            moving?.mirrored.toggle()
            refreshBrush()
        }
        return true
    }

    @discardableResult
    func rotateActive(_ step: Int) -> Bool {
        if isPasting {
            stamp?.rotate(step)
            refreshBrush()
            return true
        }
        if let move = moving {
            moving?.turn = (move.turn + step + studio.family.order) % studio.family.order
            refreshBrush()
            return true
        }
        if studio.selectedIndices.count > 1 {
            status("⌘C then ⌘V to rotate a copy of the selection")
            return true
        }
        if studio.transformSelection("rotate", { $0.spun(step) }) { return true }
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
            stampPreview = nil
            stampGrid = nil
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
        if !panning {
            lifted = hoverIndex
            if event.modifierFlags.contains(.shift), studio.tool == .place, !isPasting {
                lifted = index(at: world(p))
                preview = nil
            }
        }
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
                moving = Move(index: i, turn: tile.turn, mirrored: tile.mirrored, offset: tile.center - world(start),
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
        guard bounds.contains(p), !scrollbars.contains(p) else {
            preview = nil
            status()
            return
        }
        if isPasting {
            hover(p)
            guard let drop = stampPreview, allowed else { return }
            let first = studio.tiles.count
            var additions = drop.tiles
            if first == 0 {
                // Rebase the entire batch together, just like the first free tile.
                let anchor = additions[0].origin
                focus = focus - anchor.point.applying(turn)
                automaticFit = false
                additions = additions.map { $0.translated(by: .zero - anchor) }
            }
            studio.edit(studio.tiles + additions)
            studio.selectedIndices = IndexSet(integersIn: first..<(first + additions.count))
            return
        }
        if studio.tool == .erase {
            if let i = lifted, i == index(at: world(p)) { studio.remove(i) }
            return
        }
        if moving == nil, let i = lifted {
            if event.modifierFlags.contains(.shift) {
                if studio.selectedIndices.contains(i) { studio.selectedIndices.remove(i) }
                else { studio.selectedIndices.insert(i) }
            } else {
                studio.selection = i == studio.selection ? nil : i
            }
            preview = nil
            status()
            return
        }
        if moving != nil || length(p - start) > 1 { hover(p, preserve: true) }
        // Recheck against the entire patch before committing a local preview.
        if rhombIndex != nil, let tile = preview?.tile { verdict = table.check(tile) }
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
            tiles.append(Tile(tile.kind, turn: tile.turn, mirrored: tile.mirrored))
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
        case undecided, viewport, pan, fits(PenroseCore.Edge)
    }
    private var scrollTarget = ScrollTarget.undecided
    private var travel: CGFloat = 0
    private var lastScroll: TimeInterval = 0
    private var lastStep: TimeInterval = 0

    func scroll(at point: CGPoint, delta: CGPoint, precise: Bool,
                phase: NSEvent.Phase = [], momentum: NSEvent.Phase = [],
                flags: NSEvent.ModifierFlags = [], time: TimeInterval) {
        if !momentum.isEmpty {
            // A gesture from the previous tab cannot pan the new one.
            if case .undecided = scrollTarget { return }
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
            if space || scrollbars.contains(point) {
                scrollTarget = .pan
            } else if studio.preferences.scrollToCycle, momentum.isEmpty, studio.tool == .place, press == nil,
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

        if case .pan = scrollTarget {
            pan(CGPoint(x: delta.x, y: -delta.y) * (precise ? 1 : 24))
        } else if precise && !flags.contains(.command) {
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

    // Use the standard Edit menu actions, scoped to the first responder.
    @objc func copy(_ sender: Any?) {
        guard !studio.selectedIndices.isEmpty else { return }
        let tiles = studio.selectedIndices.map { studio.tiles[$0] }
        guard let data = try? JSONEncoder().encode(tiles) else { return }
        clipboard.clearContents()
        guard clipboard.setData(data, forType: PatchStamp.type) else {
            status("Couldn’t copy the selection", error: true)
            return
        }
        let label = tiles.count == 1 ? tiles[0].poseTitle : "\(tiles.count) tiles"
        status("Copied \(label)  ·  ⌘V to paste")
    }

    @objc func paste(_ sender: Any?) {
        guard let data = clipboard.data(forType: PatchStamp.type),
              let tiles = try? JSONDecoder().decode([Tile].self, from: data),
              let stamp = PatchStamp(tiles, family: studio.family, board: studio.tiles, patch: studio.patch) else {
            status("Copy tiles from the same tile family first", error: true)
            return
        }
        let cursor = pointer ?? midpoint
        studio.use(.place)
        self.stamp = stamp
        hover(cursor)
    }

    override func selectAll(_ sender: Any?) {
        studio.use(.place)
        studio.selectedIndices = IndexSet(integersIn: studio.tiles.indices)
        needsDisplay = true
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(copy(_:)): return !studio.selectedIndices.isEmpty
        case #selector(paste(_:)): return clipboard.availableType(from: [PatchStamp.type]) != nil
        case #selector(selectAll(_:)): return !studio.tiles.isEmpty
        default: return true
        }
    }

    private func editShortcut(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c": copy(nil)
        case "v": paste(nil)
        case "a": selectAll(nil)
        default: return false
        }
        return true
    }

    private func cycleWorkspaceTab(with event: NSEvent) -> Bool {
        guard event.keyCode == 48 else { return false }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        guard flags == .control || flags == [.control, .shift] else { return false }
        studio.cycleTab(flags.contains(.shift) ? -1 : 1)
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        cycleWorkspaceTab(with: event) || (window?.firstResponder === self && editShortcut(event)) || super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if cycleWorkspaceTab(with: event) || editShortcut(event) { return }
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        let step = event.modifierFlags.contains(.shift) ? -1 : 1
        switch event.keyCode {
        case 49:
            space = true
            stampPreview = nil
            stampGrid = nil
            preview = nil
            needsDisplay = true
        case 48 where !event.modifierFlags.contains(.control): cycle(step)
        case 51, 117: studio.removeSelection()
        case 53:
            resetInput()
            studio.use(.place)
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "1": studio.choose(studio.family.kinds[0])
            case "2": studio.choose(studio.family.kinds[1])
            case "3", "4", "5", "6":
                let index = Int(event.charactersIgnoringModifiers ?? "") ?? 0
                if index > 0 && index <= studio.family.kinds.count { studio.choose(studio.family.kinds[index - 1]) }
            case "r": studio.rotate(step)
            case "p": studio.use(.place)
            case "q" where isPasting || studio.preferences.qeRotation: studio.rotate(1)
            case "e" where isPasting || studio.preferences.qeRotation: studio.rotate(-1)
            case "x" where studio.preferences.qeRotation: studio.use(.erase)
            case "e": studio.use(.erase)
            case "h": studio.use(.pan)
            case "a": studio.set(\.bars, !studio.document.bars)
            case "m": studio.set(\.marks, !studio.document.marks)
            case "f" where event.modifierFlags.contains(.shift): fit()
            case "f": studio.flip()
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
            if isPasting, let pointer { hover(pointer) } else { status() }
        } else { super.keyUp(with: event) }
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = location(event)
        let i = index(at: world(point))
        resetInput()
        pointer = point
        if let i, !studio.selectedIndices.contains(i) { studio.selection = i }
        let menu = NSMenu()
        func item(_ title: String, _ action: Selector, key: String, shift: Bool = false) {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.keyEquivalentModifierMask = shift ? .shift : []
            entry.target = self
        }
        if !studio.selectedIndices.isEmpty {
            item(studio.selectedIndices.count > 1 ? "Copy Tiles" : "Copy Tile", #selector(copy(_:)), key: "c")
            menu.items.last?.keyEquivalentModifierMask = .command
        }
        item("Paste", #selector(paste(_:)), key: "v")
        menu.items.last?.keyEquivalentModifierMask = .command
        menu.addItem(.separator())
        if i != nil, studio.selectedIndices.count > 1 {
            item("Remove Selected Tiles", #selector(removeTile), key: "\u{8}")
        } else if let i {
            let qe = studio.preferences.qeRotation
            item("Inspect \(studio.tiles[i].poseTitle)…", #selector(inspect), key: "i")
            menu.addItem(.separator())
            item("Rotate Left \(studio.family.degrees)°", #selector(left), key: qe ? "q" : "r")
            item("Rotate Right \(studio.family.degrees)°", #selector(right), key: qe ? "e" : "r", shift: !qe)
            if studio.canFlip { item("Flip Tile", #selector(flipTile), key: "f") }
            menu.addItem(.separator())
            item("Remove Tile", #selector(removeTile), key: "\u{8}")
        } else {
            item("Fit All Tiles", #selector(fitAll), key: "f", shift: true)
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    @objc private func left() { rotateActive(1) }
    @objc private func right() { rotateActive(-1) }
    @objc private func flipTile() { studio.flip() }
    @objc private func removeTile() { studio.removeSelection() }
    @objc private func inspect() { studio.inspection = studio.selected }
    @objc private func fitAll() { fit() }

    // Name the fits right at the cursor. The pill slides to the other side
    // of the edge when necessary to keep the preview visible.
    private func choiceLabels(_ proposal: Preview) -> [String] {
        proposal.choices.map { tile in
            let repeated = proposal.choices.contains { $0.kind == tile.kind && $0.mirrored == tile.mirrored && $0.turn != tile.turn }
            return tile.poseTitle + (repeated ? " \(tile.turn * studio.family.degrees)°" : "")
        }
    }

    private func drawChoices(at p: CGPoint, _ proposal: Preview) {
        let labels: [String]
        if let tile = proposal.tile {
            labels = studio.document.strict && proposal.choices.count <= 4 ? choiceLabels(proposal) :
                ["\(tile.poseTitle)   \(proposal.index + 1) / \(proposal.choices.count)"]
        } else {
            labels = ["No fit"]
        }
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let widths = labels.map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) + 18 }
        let w = widths.reduce(6, +)
        let center = proposal.tile.map { viewPoint($0.center) } ?? p
        let gutter = CanvasScrollbars.thickness
        let x = max(6, min(bounds.width - gutter - w - 6, p.x - w/2))
        var y = center.y >= p.y ? p.y - 51 : p.y + 21
        if y < gutter + 5 || y + 31 > bounds.height - 5 { y = center.y >= p.y ? p.y + 21 : p.y - 51 }
        let box = CGRect(x: x, y: y, width: w, height: 30)
        let ink = NSColor(srgbRed: 0.08, green: 0.18, blue: 0.21, alpha: 1)
        (verdict == .legal ? ink : NSColor.systemRed).setFill()
        NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9).fill()
        var start = x + 3
        for (i, label) in labels.enumerated() {
            let rect = CGRect(x: start, y: y + 3, width: widths[i], height: 24)
            let highlighted = verdict == .legal && (i == proposal.index || labels.count == 1)
            var labelColor = NSColor.white
            if highlighted, let tile = proposal.tile {
                let swatch = studio.preferences.style.color(tile.kind)
                if swatch.brightnessComponent > 0.73 { labelColor = ink }
                swatch.setFill()
                NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            }
            (label as NSString).draw(at: CGPoint(x: start + 9, y: y + 7.5),
                withAttributes: [.font: font, .foregroundColor: labelColor])
            start += widths[i]
        }
    }

    // Only the stationary paper and placed tiles are cached. Selection,
    // defects, analysis, choices and the translucent preview stay live.
    private struct BoardFrame: Equatable {
        let bounds, imageRect: CGRect
        let anchor: CGPoint
        let scale, density: CGFloat
        let style: TileStyle
        let dots, cheer, marks, bars, red, blue, refined: Bool
        let lifted: Int?
        let gridPreview: Tile?
    }
    private var lastFrame: BoardFrame?
    private var boardImage: CGImage?
    #if DEBUG
    var cachedPixelSize: CGSize? {
        boardImage.map { CGSize(width: $0.width, height: $0.height) }
    }
    #endif

    private func drawBoard(in context: CGContext, anchor: CGPoint, lines: [AmmannGrid.Decoration]?) {
        let flags = studio.document, prefs = studio.preferences
        // AppKit can report an identity CTM on a Retina display. Use the
        // full device transform, including the backing scale. Align both
        // ends of the image to pixels to avoid resampling on pointer moves.
        let device = context.userSpaceToDeviceSpaceTransform
        let density = hypot(device.a, device.b)
        let pixels = context.convertToDeviceSpace(bounds).integral
        let imageRect = context.convertToUserSpace(pixels)
        let key = BoardFrame(bounds: bounds, imageRect: imageRect, anchor: anchor, scale: scale, density: density,
                             style: prefs.style, dots: prefs.dots, cheer: prefs.cheerEnabled,
                             marks: flags.marks, bars: flags.bars, red: flags.redBars, blue: flags.blueBars,
                             refined: flags.refined, lifted: moving?.index,
                             gridPreview: lines != nil && allowed && preview?.edge != nil ? preview?.tile : nil)
        func paint(_ c: CGContext) {
            c.saveGState()
            defer { c.restoreGState() }
            drawPaper(in: c, anchor: anchor)
            var tiles = moving?.rest ?? studio.tiles
            let large = studio.family == .rhombs && tiles.count > 500
            if large {
                // Expand the visible box by a full tile diameter.
                let area = bounds.insetBy(dx: -2.1 * scale, dy: -2.1 * scale)
                let rotation = turn
                tiles = tiles.filter { area.contains(anchor + $0.origin.point.applying(rotation) * scale) }
                if scale * density < 1 {
                    // Keep long worms visible when individual tiles are subpixel.
                    var pixels = Set<SIMD2<Int>>()
                    for tile in tiles {
                        let p = (anchor + tile.origin.point.applying(rotation) * scale) * density
                        pixels.insert(SIMD2(Int(floor(p.x)), Int(floor(p.y))))
                    }
                    c.scaleBy(x: 1 / density, y: 1 / density)
                    c.setFillColor(TileArt.ink.cgColor)
                    c.fill(pixels.map { CGRect(x: $0.x, y: $0.y, width: 1, height: 1) })
                    return
                }
            }
            c.translateBy(x: anchor.x, y: anchor.y)
            c.scaleBy(x: scale, y: scale)
            c.rotate(by: angle)
            let detail = !large || scale * density >= 6
            TileArt.draw(tiles, in: c, scale: scale, marks: detail && key.marks, bars: detail && key.bars,
                         style: key.style, refined: key.refined, grid: lines,
                         redBars: key.red, blueBars: key.blue, cheer: key.cheer && (!large || scale * density >= 16))
        }
        // Bypass the bitmap during continuous pan, zoom and resize.
        if stampGrid != nil { paint(context); return }
        guard key == lastFrame else {
            lastFrame = key
            boardImage = nil
            paint(context)
            return
        }
        let width = Int(pixels.width), height = Int(pixels.height)
        if boardImage == nil, width > 0, height > 0, width * height <= 16_000_000,
           let rgb = CGColorSpace(name: CGColorSpace.sRGB),
           let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: rgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
            bitmap.scaleBy(x: density, y: density)
            bitmap.translateBy(x: -imageRect.minX, y: -imageRect.minY)
            paint(bitmap)
            boardImage = bitmap.makeImage()
        }
        guard let boardImage else { paint(context); return }
        context.draw(boardImage, in: imageRect)
    }

    private func drawPaper(in c: CGContext, anchor: CGPoint) {
        if studio.preferences.cheerEnabled {
            Gingerbread.draw(in: c, bounds: bounds, anchor: anchor)
        } else {
            let paper = NSColor(srgbRed: 249/255, green: 248/255, blue: 244/255, alpha: 1)
            c.setFillColor(paper.cgColor)
            c.fill(bounds)
            let grid: CGFloat = 24
            c.setFillColor(NSColor(srgbRed: 0.38, green: 0.40, blue: 0.39, alpha: 0.19).cgColor)
            if studio.preferences.dots {
                for x in stride(from: anchor.x.truncatingRemainder(dividingBy: grid), through: bounds.width, by: grid) {
                    for y in stride(from: anchor.y.truncatingRemainder(dividingBy: grid), through: bounds.height, by: grid) {
                        c.fillEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                    }
                }
            }
        }
    }

    private func drawExterior(_ report: ExteriorReport, in c: CGContext, red: NSColor) {
        c.saveGState()
        defer { c.restoreGState() }
        if !report.cores.isEmpty {
            let cores = CGMutablePath()
            for hole in report.cores {
                cores.addLines(between: hole.edges.map { $0.a.point })
                cores.closeSubpath()
            }
            let amber = NSColor(srgbRed: 0.91, green: 0.55, blue: 0.06, alpha: 1)
            c.addPath(cores)
            c.setFillColor(amber.withAlphaComponent(0.14).cgColor)
            c.setStrokeColor(amber.withAlphaComponent(0.88).cgColor)
            c.setLineWidth(2.4 / scale)
            c.drawPath(using: .fillStroke)
            if !report.interruptions.isEmpty {
                c.saveGState()
                c.addPath(cores)
                c.clip()
                c.setLineDash(phase: 0, lengths: [4 / scale, 4 / scale])
                c.setLineWidth(1.4 / scale)
                c.setStrokeColor(red.withAlphaComponent(0.72).cgColor)
                for chord in report.interruptions {
                    c.move(to: chord.a)
                    c.addLine(to: chord.b)
                }
                c.strokePath()
                c.restoreGState()
            }
        }
        guard !report.collisions.isEmpty else { return }
        // Clip once to the union so competing footprints share one hatch pattern.
        let area = c.boundingBoxOfClipPath.insetBy(dx: -2.1, dy: -2.1)
        let sites = CGMutablePath()
        for tile in report.collisions where area.contains(tile.origin.point) {
            sites.addPath(tile.path)
        }
        guard !sites.isEmpty else { return }
        c.addPath(sites)
        c.setFillColor(red.withAlphaComponent(scale < 10 ? 0.36 : 0.12).cgColor)
        c.fillPath()
        guard scale >= 10 else { return }
        c.addPath(sites)
        c.clip()
        let box = c.boundingBoxOfClipPath
        guard !box.isEmpty else { return }
        let spacing = 11 / scale
        let start = floor((box.minX - box.maxY) / spacing) * spacing
        c.setStrokeColor(red.withAlphaComponent(0.56).cgColor)
        c.setLineWidth(1.5 / scale)
        for d in stride(from: start, through: box.maxX - box.minY, by: spacing) {
            c.move(to: CGPoint(x: d + box.minY, y: box.minY))
            c.addLine(to: CGPoint(x: d + box.maxY, y: box.maxY))
        }
        c.strokePath()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        let anchor = viewPoint(.zero)
        let flags = studio.document
        let lines = visibleGrid()
        drawBoard(in: c, anchor: anchor, lines: lines)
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
            if let exterior = analysis.exterior { drawExterior(exterior, in: c, red: red) }
            func badge(_ edge: PenroseCore.Edge, _ blocked: Bool, byLine: Bool = false) {
                let color = blocked ? red : (byLine ? NSColor.systemIndigo : good)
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
            for edge in analysis.forcedEdges {
                badge(edge, false, byLine: studio.inferredFits[edge] != nil)
            }
            analysis.blockedEdges.forEach { badge($0, true) }
        }
        for i in studio.selectedIndices where studio.tiles.indices.contains(i) {
            let tile = studio.tiles[i]
            outline(tile, color: .white, width: 5)
            outline(tile, color: good, width: 3)
        }
        if studio.tool == .erase, let i = hoverIndex, studio.tiles.indices.contains(i) {
            outline(studio.tiles[i], color: red, width: 4)
        }
        if let drop = stampPreview {
            c.saveGState()
            c.setAlpha(allowed ? 0.56 : 0.26)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            let grid = stampGrid.map { Array($0.decorations.suffix(drop.tiles.count)) }
            TileArt.draw(drop.tiles, in: c, scale: scale, marks: flags.marks, bars: flags.bars,
                         style: studio.preferences.style, refined: flags.refined, grid: grid,
                         redBars: flags.redBars, blueBars: flags.blueBars, cheer: studio.preferences.cheerEnabled)
            c.endTransparencyLayer()
            c.restoreGState()
            c.setLineDash(phase: 0, lengths: [5 / scale, 3 / scale])
            for tile in drop.tiles { outline(tile, color: verdict == .legal ? good : red, width: 1.8) }
            c.setLineDash(phase: 0, lengths: [])
        }
        if let proposal = preview {
            if let tile = proposal.tile {
                c.saveGState()
                c.setAlpha(allowed ? 0.56 : 0.26)
                // Confine the transparency buffer to the preview, including its strokes.
                let pad = max(0.2, 4 / scale)
                c.clip(to: tile.path.boundingBoxOfPath.insetBy(dx: -pad, dy: -pad))
                c.beginTransparencyLayer(auxiliaryInfo: nil)
                let ghost: [AmmannGrid.Decoration]? = lines != nil && proposal.edge != nil
                    ? (allowed ? previewLines.map { [$0.ghost] } : []) : nil
                TileArt.draw([tile], in: c, scale: scale, marks: flags.marks, bars: flags.bars,
                             style: studio.preferences.style, refined: flags.refined, grid: ghost,
                             redBars: flags.redBars, blueBars: flags.blueBars, cheer: studio.preferences.cheerEnabled)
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
