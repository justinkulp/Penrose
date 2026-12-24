#if DEBUG
import AppKit
import PenroseCore

@MainActor func checkPatchStamp(_ studio: Studio, _ canvas: TableView,
                               click: (CGPoint, NSEvent.ModifierFlags) -> Void,
                               key: (String, UInt16, NSEvent.ModifierFlags) -> Void,
                               require: (Bool, String) -> Void) {
    for square in [Kind.octSquare, .dodecSquare] {
        let cursor = CGPoint(x: 1.24, y: -0.9)
        var stamp = PatchStamp([Tile(square)], family: square.family, board: [], patch: Patch([]))!
        for turn in 0..<square.family.order {
            let copy = stamp.placement(at: cursor, scale: 100, free: true).tiles[0]
            let reference = Tile.floating(square, turn: turn % (square.family.order / 4), center: cursor)
            require(copy.turn == turn && copy.matchingPose == reference, "Pasted square preserves its exact footprint")
            stamp.rotate(1)
        }
    }

    // A disconnected pair fixes the relative displacement independently of
    // snapping. A 30° turn carries the vector (2,0) to exactly 2ζ.
    studio.switchTo(.boyleF4)
    studio.set(\.strict, true)
    studio.use(.place)
    let zero = Vertex.zero(order: 12)
    let pair = [Tile(.f4Dodecagon, at: zero, turn: 11, mirrored: true),
                Tile(.f4Square, at: Vertex(2, 0, 0, 0, order: 12), turn: 0)]
    studio.edit(pair, fit: true)
    click(canvas.viewPoint(pair[0].center), [])
    let second = canvas.viewPoint(pair[1].center)
    click(second, .shift)
    require(studio.selectedIndices == IndexSet([0, 1]), "Shift-click adds to the selection")
    click(second, .shift)
    require(studio.selected == pair[0], "Shift-click toggles one tile")
    click(second, .shift)
    key("c", 8, .command)
    let source = studio.activeTabID
    studio.newTab()
    let destination = studio.activeTabID
    key("v", 9, .command)
    require(canvas.stampPreview?.tiles.map(\.turn) == [11, 0] && studio.tiles.isEmpty,
            "Paste previews the original pose in another tab")
    key("q", 12, [])
    key("e", 14, [])
    require(canvas.stampPreview?.tiles.map(\.turn) == [11, 0], "Q/E invert exactly during paste")
    key("q", 12, [])
    click(canvas.viewPoint(.zero), [])
    let expected = [Tile(.f4Dodecagon, at: zero, turn: 0, mirrored: true),
                    Tile(.f4Square, at: Vertex(0, 2, 0, 0, order: 12), turn: 1)]
    require(studio.tiles == expected && !canvas.isPasting, "Paste preserves exact relative coordinates and handedness")
    studio.undo()
    require(studio.tiles.isEmpty && !studio.canUndo, "Undo an entire paste once")
    studio.redo()
    require(studio.tiles == expected, "Redo the rotated patch")
    key("a", 0, .command)
    key("\u{7f}", 51, [])
    require(studio.tiles.isEmpty, "Delete a selection together")
    studio.undo()
    studio.selectTab(source)
    require(studio.tiles == pair && studio.selectedIndices == IndexSet([0, 1]), "Tabs keep their own selection")
    studio.selectTab(destination)
    studio.switchTo(.rhombs)
    key("v", 9, .command)
    require(!canvas.isPasting, "Reject a pasted patch from another family")

    let first = Tile(.thick)
    let patch = Patch([first])
    guard let wrong = patch.placements(on: first.edges[0], kind: .thick, strict: false)
        .first(where: { patch.check($0) == .mismatch }) else {
        require(false, "Need an edge mismatch fixture")
        return
    }
    studio.edit([wrong], fit: true)
    click(canvas.viewPoint(wrong.center), [])
    key("c", 8, .command)
    studio.edit([first], fit: true)
    key("v", 9, .command)
    key("\u{1b}", 53, [])
    require(!canvas.isPasting && studio.tiles == [first], "Escape cancels paste")
    key("v", 9, .command)
    click(canvas.viewPoint(wrong.center), [])
    require(studio.tiles == [first] && canvas.stampPreview?.tiles == [wrong],
            "Strict paste rejects a mismatch without substituting another orientation")
    studio.set(\.strict, false)
    click(canvas.viewPoint(first.center), [])
    require(studio.tiles == [first] && canvas.isPasting, "Defect mode still rejects overlapping copies")
    click(canvas.viewPoint(wrong.center), [])
    require(studio.tiles == [first, wrong] && !studio.patch.mismatchedEdges.isEmpty,
            "Defect paste preserves the copied orientation on a snapped edge")
    key("a", 0, .command)
    key("c", 8, .command)
    studio.start(nil)
    studio.set(\.strict, true)
    key("v", 9, .command)
    click(canvas.viewPoint(.zero), [])
    require(studio.tiles.isEmpty && canvas.stampPreview?.verdict == .mismatch,
            "Strict paste checks contacts inside the selection too")
}
#endif
