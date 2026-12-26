#if DEBUG
import AppKit
import SwiftUI
import PenroseCore

@MainActor func checkInflation(_ studio: Studio, snapshot: (String, Bool) -> Void,
                               require: (Bool, String) -> Void) {
    let action = PatchOperation.inflate
    let family = studio.family
    defer { studio.switchTo(family) }

    // Counts include only the given replacement. One triangle gives three 18-tile
    // wheels and a central triangle. Their 51 vertices seed the next step.
    // The second step gives 51 × 18 + 37 × 1 + 18 × 5 = 1045.
    // The old global fill pass appended three more boundary triangles.
    let fixtures: [(Kind, Int, Int)] = [
        (.thick, 7, 28), (.kite, 6, 25), (.octSquare, 9, 61),
        (.dodecSquare, 9, 185), (.triangle, 55, 1045)
    ]
    do {
        try checkUnverifiedInflation(require)
        for (kind, firstCount, secondCount) in fixtures {
            studio.switchTo(kind.family)
            let seed = [Tile(kind)]
            let previous = studio.tiles
            studio.edit(seed, fit: true)
            let source = studio.document

            if kind == .thick {
                studio.operation = action
                snapshot("inflation", true)
                require(studio.canvas?.window?.attachedSheet != nil && studio.document == source,
                        "Inflation sheet previews without editing")
                studio.operation = nil
                RunLoop.main.run(until: Date().addingTimeInterval(0.45))

                try snapshotThreeInflations()

                // For a = 3·2⁴⁶, aφ fits the coordinate cap but aφ² has coefficient 2a.
                studio.edit([Tile(.thick, at: Vertex(3 << 46, 0, 0, 0))], fit: true)
                let distant = studio.document
                let first = try action.result(studio.tiles)
                let failed = try? action.preview(studio.tiles, strict: true, steps: 2)
                require(first.count == firstCount && failed == nil && studio.document == distant,
                        "A failed second step leaves the source intact")
                studio.undo()
                require(studio.document == source, "Failed inflation adds no Undo entry")
            }
            if kind == .triangle {
                for steps in [0, 12] {
                    let invalid = try? action.preview(seed, strict: true, steps: steps)
                    require(invalid == nil && studio.document == source, "Reject \(steps) inflation steps safely")
                }
            }

            let once = try action.preview(seed, strict: true).tiles
            let twice = try action.result(once)
            let preview = try action.preview(seed, strict: true, steps: 2).tiles
            require(once.count == firstCount && preview.count == secondCount && preview == twice &&
                    studio.document == source, "Two steps match consecutive inflations · " + kind.family.title)
            studio.acceptTransform(preview)
            require(studio.family == kind.family && studio.tiles == twice, "Apply both inflation steps together")
            studio.undo()
            require(studio.document == source, "One Undo restores both steps · " + kind.family.title)
            if previous != seed { studio.undo() }
        }
    } catch { require(false, "Inflation failed for \(studio.family.title): \(error)") }
}

@MainActor private func checkUnverifiedInflation(_ require: (Bool, String) -> Void) throws {
    // Completing tiles on the outside can also seal an open notch.
    let notch = [
        Tile(.thick, at: Vertex(0, 1, 0, 1), turn: 9), Tile(.thin, at: Vertex(0, 1, 0, 1), turn: 5),
        Tile(.thin, at: Vertex(-1, 0, 0, 1), turn: 7), Tile(.thin, at: Vertex(-1, 0, -1, 0), turn: 9),
        Tile(.thin, at: Vertex(1, -1, 0, -1), turn: 1), Tile(.thick, at: Vertex(1, 0, 1, -1), turn: 7),
        Tile(.thick, at: Vertex(2, 0, 1, -2)), Tile(.thin, at: Vertex(2, 0, 2, -1))
    ]
    let enclosed = try PatchOperation.inflate.preview(notch, strict: true)
    require(HoleSolver.holes(in: notch).isEmpty && HoleSolver.holes(in: enclosed.tiles).count == 1 &&
            enclosed.warning?.contains("from 0 to 1") == true, "Warn if inflation creates an enclosed hole")

    let studio = Studio(restore: false)
    studio.switchTo(.socolar)
    // The second local substitution encloses eight exterior notches.
    let source = [Tile(.dodecSquare)]
    studio.edit(source)
    studio.set(\.bars, false)
    studio.set(\.marks, false)
    let before = studio.document
    let action = PatchOperation.inflate
    let output = try action.preview(source, strict: false, steps: 2)
    guard let why = output.warning else {
        require(false, "Warn before replacing the board when new holes appear")
        return
    }
    require(why.contains("Step 2") && why.contains("from 0 to 8"), "Name the unverified step even with markings hidden")
    let request = TransformSheet.Request(studio: studio, steps: 2)
    func current() -> Bool { TransformSheet.Request(studio: studio, steps: 2) == request }
    let cancelled = output.apply(to: studio, red: false, blue: false, isCurrent: current) { alert in
        require(alert.messageText.contains("inflation") && alert.informativeText.contains(why) &&
                !alert.informativeText.contains("source stays") && alert.buttons.first?.keyEquivalent == "\r",
                "Explain replacement and default to Cancel for an unverified inflation")
        return .alertFirstButtonReturn
    }
    require(!cancelled && studio.document == before && current(), "Cancel preserves the original marked patch")
    let stale = output.apply(to: studio, red: false, blue: false, isCurrent: current) { _ in
        studio.edit([Tile(.hexagon)])
        return .alertSecondButtonReturn
    }
    require(!stale && studio.tiles == [Tile(.hexagon)], "A stale inflation warning cannot overwrite a new edit")
    studio.undo()
    let refreshed = try action.preview(studio.tiles, strict: true, steps: 2)
    let next = TransformSheet.Request(studio: studio, steps: 2)
    let applied = refreshed.apply(to: studio, red: true, blue: true, isCurrent: {
        TransformSheet.Request(studio: studio, steps: 2) == next
    }) { _ in .alertSecondButtonReturn }
    require(applied && studio.tiles == output.tiles && refreshed.warning == why,
            "Use Anyway applies exactly the reviewed inflation")
    studio.undo()
    require(studio.document == before, "One Undo restores the input and both display settings")
}

@MainActor private func snapshotThreeInflations() throws {
    let sample = Studio(restore: false)
    sample.switchTo(.rhombs)
    sample.start(.star)
    let pane = NSHostingView(rootView: TransformSheet(studio: sample, operation: .inflate, steps: 3)
        .preferredColorScheme(.light).tint(.pine))
    let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 600, height: 560),
                        styleMask: [.titled], backing: .buffered, defer: false)
    panel.contentView = pane
    panel.ignoresMouseEvents = true
    panel.orderBack(nil)
    defer { panel.orderOut(nil) }
    // Allow the stepper debounce and asynchronous preview to finish before sizing.
    RunLoop.main.run(until: Date().addingTimeInterval(0.55))
    panel.setContentSize(pane.fittingSize)
    pane.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    if let bitmap = pane.bitmapImageRepForCachingDisplay(in: pane.bounds) {
        pane.cacheDisplay(in: pane.bounds, to: bitmap)
        let file = URL(fileURLWithPath: ".build/inflation-three-steps.png")
        try bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }
}
#endif
