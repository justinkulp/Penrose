#if DEBUG
import AppKit
import PenroseCore

@MainActor func checkPatchStamp(_ studio: Studio, _ canvas: TableView,
                               click: (CGPoint, NSEvent.ModifierFlags) -> Void,
                               key: (String, UInt16, NSEvent.ModifierFlags) -> Void,
                               event: (NSEvent.EventType, CGPoint, NSEvent.ModifierFlags) -> NSEvent,
                               snapshot: (String) -> Void,
                               require: (Bool, String) -> Void) {
    func drag(_ from: CGPoint, to: CGPoint, during: () -> Void = {}) {
        let end = canvas.viewPoint(to)
        canvas.mouseDown(with: event(.leftMouseDown, canvas.viewPoint(from), []))
        canvas.mouseDragged(with: event(.leftMouseDragged, end, []))
        during()
        canvas.mouseUp(with: event(.leftMouseUp, end, []))
    }

    for family in Family.allCases {
        let group = Array(Example.choices(family)[0].tiles(family).prefix(6))
        let grip = group.count - 1
        var drag = PatchStamp(group, family: family, board: [], patch: Patch([]), grip: grip)!
        let center = group[grip].center
        var agrees = true
        for _ in 0..<family.order {
            let drop = drag.placement(at: center + CGPoint(x: 0.7, y: 0.4), scale: 100, free: true)
            agrees = agrees && drop.verdict == TileNeighborhood().check(drop.tiles, family: family)
            drag.rotate(1)
        }
        require(agrees && drag.placement(at: center, scale: 100, free: true).tiles == group,
                "Rigid turns match full validation and close exactly · " + family.title)
    }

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

    // The free square and the sample square occupy exactly the same
    // polygon. Only the registered one agrees with all four neighbors.
    for wrong in [Tile(.octSquare, at: Vertex(1, 1, -1, -1, order: 8)),
                  Tile(.dodecSquare, at: Vertex(0, 0, -1, 0, order: 12), turn: 2)] {
        let family = wrong.kind.family
        studio.switchTo(family)
        studio.use(.place)
        let marks = studio.document.marks, bars = studio.document.bars
        studio.set(\.marks, false)
        studio.set(\.bars, false)
        let sample = AmmannGrid.preservingFit(OtherTilings.example(family))
        let correct = sample.first { $0.matchingPose == wrong }!
        let sides = Set(wrong.edges.map(\.reversed))
        let collar = sample.filter { !sides.isDisjoint(with: $0.edges) }
        let patch = Patch(collar)
        require(patch.check(correct) == .legal && patch.check(wrong) == .mismatch,
                "Only the marked square agrees with the rim · " + family.title)
        let shift = Vertex(4, 0, 0, 0, order: family.order)
        let partner = correct.translated(by: shift)
        for held in [[correct], [wrong], [wrong, partner]] {
            let valid = held[0] == correct
            let label = "\(family.title), \(held.count) tile(s), \(valid ? "matching" : "mismatched")"
            let loose = held.map { $0.translated(by: shift) }
            let before = collar + loose
            studio.set(\.strict, true)
            studio.edit(before, fit: true)
            studio.selectedIndices = IndexSet(integersIn: collar.count..<before.count)
            let revision = studio.boardRevision
            func move() {
                drag(loose[0].center, to: wrong.center) {
                    let preview = held.count == 1 ? canvas.preview?.tile.map { [$0] } : canvas.stampPreview?.tiles
                    require(preview == held && studio.tiles == before, "Exact rigid drag preview · " + label)
                }
            }
            move()
            if !valid {
                require(studio.boardRevision == revision && studio.tiles == before,
                        "Strict rejects the entire drag with hidden conflicting marks · " + label)
                studio.set(\.strict, false)
                move()
            }
            require(studio.tiles == collar + held, "Drag commits the held poses · " + label)
            studio.selectedIndices = IndexSet(integersIn: collar.count..<before.count)
            canvas.copy(nil)
            studio.undo()
            require(studio.tiles == before, "Undo the accepted drag once · " + label)

            studio.edit(collar, fit: true)
            canvas.zoom(by: 0.5)
            studio.set(\.strict, true)
            canvas.paste(nil)
            let center = held.reduce(CGPoint.zero) { $0 + $1.center } * (1 / CGFloat(held.count))
            let point = canvas.viewPoint(center)
            canvas.mouseMoved(with: event(.mouseMoved, point, []))
            require(canvas.stampPreview?.tiles == held && canvas.stampPreview?.verdict == (valid ? .legal : .mismatch),
                    "Rigid paste checks hidden markings without refitting · " + label)
            click(point, [])
            if !valid {
                require(studio.tiles == collar && canvas.stampPreview?.tiles == held,
                        "Strict leaves the rejected paste intact · " + label)
                studio.set(\.strict, false)
                click(point, [])
            }
            require(studio.tiles == collar + held, "Paste commits exactly the preview · " + label)
            studio.undo()
            require(studio.tiles == collar, "Undo the accepted paste once · " + label)
        }
        studio.set(\.marks, marks)
        studio.set(\.bars, bars)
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
    key("r", 15, [])
    let rotated = studio.tiles
    require(rotated.map(\.turn) == [0, 1] && rotated[1].origin - rotated[0].origin == Vertex(0, 2, 0, 0, order: 12)
            && rotated[0].mirrored && studio.selectedIndices == IndexSet([0, 1]),
            "R rotates the stationary selection rigidly")
    key("R", 15, .shift)
    require(studio.tiles == pair, "Shift-R restores the stationary selection exactly")
    key("c", 8, .command)
    require(studio.clusterIndicator.clipboard == pair, "Clipboard shows both copied tiles")
    snapshot("cluster")
    let source = studio.activeTabID
    studio.newTab()
    let destination = studio.activeTabID
    key("v", 9, .command)
    require(canvas.stampPreview?.tiles.map(\.turn) == [11, 0] && studio.tiles.isEmpty,
            "Paste previews the original pose in another tab")
    require(studio.clusterIndicator.action == "Pasting" && studio.clusterIndicator.active.count == 2,
            "Cluster indicator follows paste across tabs")
    key("r", 15, [])
    key("R", 15, .shift)
    require(canvas.stampPreview?.tiles.map(\.turn) == [11, 0], "R and Shift-R invert exactly during paste")
    key("r", 15, [])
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

    click(canvas.viewPoint(pair[1].center), .shift)
    key("x", 7, .command)
    require(studio.tiles == [pair[1]] && studio.clusterIndicator.clipboard == [pair[0]],
            "Cut only the selected tile")
    key("v", 9, .command)
    click(canvas.viewPoint(pair[0].center), [])
    require(studio.tiles == [pair[1], pair[0]], "Paste the cut tile with its exact turn and hand")
    studio.undo()
    require(studio.tiles == [pair[1]], "Undo the single paste")
    studio.undo()
    require(studio.tiles == pair, "Undo the single cut")

    // Grab off-center on the second selected tile. The fixed tile separates
    // their indices so moving by removal and appending would change the order.
    let fixed = Tile(.f4Dodecagon, at: Vertex(-2, 0, 0, 0, order: 12))
    let board = [pair[0], fixed, pair[1]]
    studio.edit(board, fit: true)
    func selectPair() {
        click(canvas.viewPoint(pair[0].center), [])
        click(canvas.viewPoint(pair[1].center), .shift)
    }
    selectPair()
    let selected = IndexSet([0, 2])
    let grab = (pair[1].center * 3 + pair[1].vertices[0].point) * 0.25
    let target = grab + fixed.center * 0.5
    drag(grab, to: target) {
        snapshot("moving-group")
        require(studio.tiles == board && studio.clusterIndicator.action == "Moving" &&
                studio.clusterIndicator.active.count == 2, "Preview the group without changing the board")
        key("\u{1b}", 53, [])
    }
    require(studio.tiles == board && studio.selectedIndices == selected && studio.clusterIndicator.action == nil,
            "Escape cancels a group drag and ignores the subsequent release")
    drag(grab, to: CGPoint(x: 100, y: 100))
    require(studio.tiles == board && studio.selectedIndices == selected && studio.clusterIndicator.action == nil,
            "An off-board drop restores the group and clears the drag badge")
    drag(grab, to: target) {
        key("r", 15, [])
        require(studio.clusterIndicator.active.map(\.turn) == [0, 1], "R turns both tiles in the drag preview")
        key("R", 15, .shift)
    }
    let moved = studio.tiles
    let delta = moved[0].origin - pair[0].origin
    require(moved == [pair[0].translated(by: delta), fixed, pair[1].translated(by: delta)] &&
            length((grab + delta.point) - target) * canvas.scale < 1 && studio.selectedIndices == selected,
            "Drag translates the selection rigidly, preserving grab offset and board order")
    require(studio.clusterIndicator.action == nil && studio.clusterIndicator.clipboard == [pair[0]],
            "Moving leaves the earlier cut on the clipboard")
    studio.undo()
    require(studio.tiles == board, "Undo the group move once")
    studio.redo()
    require(studio.tiles == moved, "Redo the exact group move")
    studio.undo()
    selectPair()
    key("x", 7, .command)
    require(studio.tiles == [fixed] && studio.selectedIndices.isEmpty && studio.clusterIndicator.clipboard == pair,
            "Cut a noncontiguous selection without removing other tiles")
    studio.undo()
    require(studio.tiles == board, "Undo the group cut once")
    studio.redo()
    key("v", 9, .command)
    click(canvas.viewPoint((pair[0].center + pair[1].center) * 0.5), [])
    require(studio.tiles == [fixed] + pair, "Paste the cut group with its exact relative poses")
    studio.undo()
    require(studio.tiles == [fixed], "Undo the group paste once")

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
    // Drag the far tile. Only its companion can snap to the stationary
    // rhomb, and it would put the wrong arrows on their common edge.
    let step = Vertex(3, 0, 0, 0)
    let near = wrong.translated(by: step)
    let far = near.translated(by: step)
    let loose = [near, first, far]
    studio.edit(loose, fit: true)
    click(canvas.viewPoint(near.center), [])
    click(canvas.viewPoint(far.center), .shift)
    let almost = near.center + CGPoint(x: 0.04, y: 0)
    drag(far.center, to: almost)
    require(studio.tiles == loose && studio.selectedIndices == selected, "Strict rejects a mismatched group snap")
    studio.set(\.strict, false)
    drag(near.center, to: first.center)
    require(studio.tiles == loose && studio.selectedIndices == selected, "Defect rejects an overlapping group")
    drag(far.center, to: almost)
    require(studio.tiles == [wrong, first, near] && !studio.patch.mismatchedEdges.isEmpty,
            "Defect snaps the whole group exactly by the tile away from the pointer")
    studio.undo()
    require(studio.tiles == loose, "Undo a snapped group move")
    studio.set(\.strict, true)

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
