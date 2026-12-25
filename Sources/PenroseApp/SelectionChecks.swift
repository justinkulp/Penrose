#if DEBUG
import AppKit
import PenroseCore

@MainActor func checkSelectionTool(_ studio: Studio, _ canvas: TableView,
                                   click: (CGPoint, NSEvent.ModifierFlags) -> Void,
                                   key: (String, UInt16, NSEvent.ModifierFlags) -> Void,
                                   event: (NSEvent.EventType, CGPoint, NSEvent.ModifierFlags) -> NSEvent,
                                   snapshot: (String) -> Void,
                                   require: (Bool, String) -> Void) {
    func drag(_ a: CGPoint, _ b: CGPoint, _ flags: NSEvent.ModifierFlags = [], during: () -> Void = {}) {
        canvas.mouseDown(with: event(.leftMouseDown, a, flags))
        canvas.mouseDragged(with: event(.leftMouseDragged, b, flags))
        during()
        canvas.mouseUp(with: event(.leftMouseUp, b, flags))
    }

    // A single vertex contact is enough to detect an otherwise invisible
    // change of lattice coordinates. No shared edge can snap this pair back.
    studio.use(.place)
    for kind in [Kind.thick, .kite, .octSquare, .dodecSquare, .triSquare, .c4Rhomb, .f4Hexagon] {
        studio.switchTo(kind.family)
        let bare = Tile(kind, at: .unit(0, order: kind.family.order), turn: 1, mirrored: kind.canMirror)
        // Include the stored registration of an isolated imported A1 tile.
        let held = AmmannGrid.preservingFit([bare], legacy: true)[0]
        let board = kind == .thick ? [Tile(.thick, turn: 8), held] : [held]
        studio.edit(board, fit: true)
        let p = canvas.viewPoint(held.center)
        let away = p + CGPoint(x: 0, y: 80)
        let revision = studio.boardRevision
        for flags: NSEvent.ModifierFlags in [[], .option] {
            canvas.mouseDown(with: event(.leftMouseDown, p, flags))
            canvas.mouseDragged(with: event(.leftMouseDragged, away, flags))
            canvas.mouseDragged(with: event(.leftMouseDragged, p, flags))
            let home = canvas.preview?.tile
            canvas.mouseUp(with: event(.leftMouseUp, p, flags))
            require(home == held && studio.tiles == board && studio.boardRevision == revision,
                    "Return a drag to its exact origin without an edit · " + kind.family.title)
        }
    }

    studio.switchTo(.rhombs)
    let lone = Tile(.thick)
    studio.edit([lone], fit: true)
    studio.selection = 0
    let revision = studio.boardRevision
    let emptyPoint = canvas.viewPoint(lone.center) + CGPoint(x: 180, y: 0)
    drag(emptyPoint, emptyPoint + CGPoint(x: 30, y: 0), .shift)
    require(studio.boardRevision == revision && studio.selected == lone,
            "Shift-dragging empty space in Place leaves the board and selection untouched")

    canvas.zoom(by: 3.28 / canvas.scale)
    let grip = canvas.viewPoint(lone.center)
    var offered: Tile?
    drag(grip, grip + CGPoint(x: 36, y: 0)) { offered = canvas.preview?.tile }
    require(offered != nil && offered != lone && studio.tiles.count == 1 && studio.tiles.first == offered,
            "Drag a selected tile at low zoom without placing another one")
    studio.undo()
    require(studio.tiles == [lone], "Undo the zoomed-out drag once")
    let edgePoint = canvas.viewPoint((lone.edges[0].a.point + lone.edges[0].b.point) * 0.5)
    canvas.mouseMoved(with: event(.mouseMoved, edgePoint, []))
    require(canvas.preview?.edge == lone.edges[0], "Open edges still offer placements at low zoom")

    // In the rotated view, the five centers run counterclockwise from the top.
    let star = [1, 3, 5, 7, 9].map { Tile(.thick, turn: $0) }
    studio.edit(star, fit: true)
    let origin = canvas.viewPoint(.zero)
    let centers = star.map { canvas.viewPoint($0.center) }
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { origin + CGPoint(x: x, y: y) * canvas.scale }
    let blank = point(-1.2, 1.2)

    key("s", 1, [])
    require(studio.tool == .select, "S activates Select")
    let edge = star[0].edges[1]
    let midpoint = canvas.viewPoint((edge.a.point + edge.b.point) * 0.5)
    canvas.mouseMoved(with: event(.mouseMoved, midpoint, []))
    require(canvas.preview == nil, "Select suppresses the placement preview on an open edge")
    click(midpoint, [])
    require(studio.tiles == star, "Clicking an open edge in Select adds no tile")
    click(centers[0], [])
    require(studio.selection == 0, "Click a tile to select it")
    click(centers[1], .shift)
    require(studio.selectedIndices == IndexSet([0, 1]), "Shift-click adds a tile in Select")
    click(centers[1], .shift)
    require(studio.selection == 0, "Shift-click again removes it")
    click(blank, [])
    require(studio.selectedIndices.isEmpty && studio.tiles == star, "Click empty space to clear without placing")

    studio.selectedIndices = IndexSet([0, 1])
    key("r", 15, [])
    require(studio.tiles == star && studio.hintIsError, "Reject group rotation overlapping stationary neighbors")
    studio.selection = nil

    // The box cuts through the right rhomb but misses its center.
    drag(blank, point(0.35, 0.1)) { snapshot("box-selection") }
    require(studio.selectedIndices == IndexSet([0, 1]), "Box selects only enclosed centers")
    drag(point(-1.2, -1.2), point(-0.2, 0.6), .shift)
    require(studio.selectedIndices == IndexSet([0, 2]), "Shift-box removes one tile and adds another")
    drag(blank, point(1, -1)) { key("\u{1b}", 53, []) }
    require(studio.selectedIndices == IndexSet([0, 2]) && studio.tool == .select,
            "Escape cancels a box and preserves the prior selection after mouse up")
    key("\u{1b}", 53, [])
    require(studio.selectedIndices.isEmpty && studio.tool == .select, "Escape clears selection and keeps Select")

    key("a", 0, .command)
    require(studio.tool == .select && studio.selectedIndices == IndexSet(integersIn: star.indices),
            "Command-A selects all and stays in Select")
    let start = origin + (centers[3] - origin) * 1.25
    let end = point(-0.8, -0.25)
    drag(start, end, .shift)
    require(studio.selectedIndices == IndexSet([0, 1, 4]) && studio.tiles == star,
            "Shift-drag from a selected tile toggles the boxed pair without moving it")
    click(centers[0], [])
    drag(start, end)
    let pair = IndexSet([2, 3])
    require(studio.selectedIndices == pair && studio.tiles == star, "Start a new box on an unselected tile")
    key("c", 8, .command)
    require(studio.clusterIndicator.clipboard == [star[2], star[3]], "Copy the boxed pair")
    drag(centers[3], centers[3] - CGPoint(x: 0, y: 0.5 * canvas.scale))
    let shift = studio.tiles[3].origin - star[3].origin
    var moved = star
    for i in pair { moved[i] = star[i].translated(by: shift) }
    require(shift != .zero && studio.tiles == moved && studio.selectedIndices == pair && studio.tool == .select,
            "Drag a selected tile to move only the boxed group")
    studio.undo()
    require(studio.tiles == star && studio.clusterIndicator.clipboard == [star[2], star[3]],
            "One undo restores the star without changing the clipboard")

    // The middle is equally close to two vertices. Half a turn relabels
    // the first square, so reselecting the pivot on tab return would drift.
    studio.switchTo(.squareTriangle)
    let squares = [Tile(.triSquare), Tile(.triSquare, at: .unit(0, order: 12))]
    studio.edit(squares, fit: true)
    studio.selectedIndices = IndexSet(integersIn: 0..<2)
    let source = studio.activeTabID
    for _ in 0..<6 { key("r", 15, []) }
    require(studio.tiles != squares, "Turn two squares halfway around their shared edge endpoint")
    studio.newTab()
    let empty = studio.activeTabID
    studio.selectTab(source)
    key("a", 0, .command)
    for _ in 0..<6 { key("r", 15, []) }
    require(studio.tiles == squares, "A full group turn keeps its exact pivot across tab switches")
    studio.closeTab(empty)

    for family in Family.allCases {
        studio.switchTo(family)
        studio.start(Example.choices(family)[0])
        let example = studio.tiles
        key("s", 1, [])
        let inset = CanvasScrollbars.thickness + 3
        let box = canvas.bounds.insetBy(dx: inset, dy: inset)
        drag(CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY))
        require(!example.isEmpty && studio.tiles == example && studio.selectedIndices == IndexSet(integersIn: example.indices),
                "Box-select the entire fitted example · " + family.title)
        key("r", 15, [])
        require(studio.tiles != example, "Rotate the selected example · " + family.title)
        key("R", 15, .shift)
        require(studio.tiles == example, "Reverse the group turn exactly · " + family.title)
        studio.undo()
        require(studio.tiles != example, "Undo group turn as one operation · " + family.title)
        studio.redo()
        require(studio.tiles == example, "Redo group turn · " + family.title)
    }
}
#endif
