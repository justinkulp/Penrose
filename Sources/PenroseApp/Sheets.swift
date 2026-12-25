import SwiftUI
import PenroseCore

struct Guide: View {
    let controls: Controls
    @Environment(\.dismiss) private var dismiss
    @State private var showShortcuts = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Using the tabletop").font(.title2.bold())
                Spacer()
                Picker("Help topic", selection: $showShortcuts) {
                    Text("Guide").tag(false)
                    Text("Shortcuts").tag(true)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            ScrollView {
                if showShortcuts { shortcuts } else { instructions }
            }.id(showShortcuts).frame(height: 430)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }.font(.system(size: 13)).lineSpacing(2).padding(25).frame(width: 535).foregroundStyle(Color.ink)
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pick a tile, then click to place it. Hover over an open edge to preview a fit. Press \(controls.label(.nextFit)) to cycle fits or \(controls.label(.previousFit)) to go back. Scroll cycling is optional in Settings (⌘,). Hold Option for free placement.")
            Text("Pan with the scrollbars or hold Space while dragging or scrolling, even over a placement choice. Press \(controls.label(.fit)) to fit all tiles.")
            Text("Select and inspect").font(.headline)
            Text("Click a tile to select it. With Select (\(controls.label(.select))), drag a box from empty space or an unselected tile to select by tile centers. Hold Shift to toggle tiles. Esc cancels a box or clears the selection. Press \(controls.label(.place)) to place tiles again.")
            Text("Click Inspect, press \(controls.label(.inspect)) or right-click a selected tile to see its exact coordinates and edge markings. For a group, browse tiles in board order and check counts by species and distinct vertices. Copy all gives a tab-separated table (TSV) with tile numbers, orientations and vertex coordinates.")
            Text("Move and copy").font(.headline)
            Text("Drag a selected tile to move the whole selection. Press \(controls.label(.rotateLeft)) to rotate left or \(controls.label(.rotateRight)) to rotate right. This works on a selection, during a drag and while previewing a paste. Dragging off the board cancels the move.")
            Text("Press ⌘X to cut or ⌘C to copy. The tab bar shows a thumbnail and tile count. Press ⌘V on a board of the same family, then click to paste or press Esc to cancel.")
            Text("Patch tools").font(.headline)
            Text("Patch → Inflate (\(controls.label(.inflate))) repeats inflation for the number of steps you choose. The preview shows the total scale. ⌘Z undoes all steps together.")
            Text("Patch → Convert pairs rhombs with kites and darts, Ammann–Beenker with C4, and Socolar with F4. Preview the result before replacing the other board. The source stays available.")
            Text("Use Examples for a sample patch. On Penrose boards, choose Patch → Build decapod to grow ten worms. Expand Statistics to count tiles and holes or check the covered area.")
            Text("Matching rules").font(.headline)
            Text("Rhomb arrows must agree in direction and number. For kites and darts, dots meet dots and rings meet rings. Square–triangle uses local vertex stars.")
            Text("On Ammann–Beenker and Socolar, Strict checks vertex stars, complete keys, edge arrows and A1 crossings, even when hidden. Cycle through any compatible markings. Use Defect to break a match.")
            Text("Press \(controls.label(.marks)) for edge arrows and vertex markings. Socolar tiles show their sectors of a shared key. Inspect a tile to see the full key’s rotation at each corner. Markings stay with the tile, even at a broken seam.")
            Text("Press \(controls.label(.lines)) for lines. On Penrose boards, the five colors show the five directions of one pattern. On Ammann–Beenker and Socolar, click the line name to choose the Boyle–Steinhardt A1 grid.")
            Text("Boyle’s C4 and F4 have separate vertex tiles. Use Markings to show edge arrows and the two line patterns. Strict checks both patterns even when hidden. Match every shared segment, including its color and arrow direction.")
            Text("The brush offers both faces on C4 and F4. Dragging keeps the current face and angle. Press \(controls.label(.flip)) to flip an asymmetric tile or brush, including the F4 vertex.")
            Text("Press \(controls.label(.forced)) for local forced moves. On Penrose, C4 and F4 boards, choose Patch → Extend Ammann lines to assume the pieces share one grid across gaps. Indigo plus signs show edges with one fit after extrapolation. This cannot guarantee completion.")
            Text("Turn on Auto Complete to repeat forced rounds after each placement or paste. On Ammann–Beenker and Socolar, forced moves and hole fills require unique keys, arrows and A1 lines, even when hidden. ⌘Z undoes the whole placement. Click Line conflict to visit each highlighted site.")
            Text("On rhomb boards, Patch → Extend around defects keeps amber decapods open. Dashed chords show where lines would miss across the hole. Red hatching marks conflicting tiles or proposals. Place all adds one compatible round. Undecided edges have multiple fits.")
            Text("Strict checks new contacts locally. A matched patch can still reach a dead end. Defect allows conflicting marks and shows them in red. Both modes reject overlaps and partial edge contacts.")
            Text("Tabs and files").font(.headline)
            Text("Click the + button or press \(controls.label(.newTab)) to open a blank tab. Drag tabs to reorder them. Right-click a tab and choose Duplicate Tab to try a different move on a copy. A dot marks unsaved changes.")
            Text("Each tab holds seven boards, one per tile family. Press \(controls.label(.save)) to save that tab as JSON, \(controls.label(.open)) to open files or \(controls.label(.boards)) to toggle the folder browser. The trash button clears the current board. Undo restores it.")
            Text("Press \(controls.label(.export)) to open Export and choose PDF or SVG for the current patch.")
        }
    }

    private var shortcuts: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rebind shortcuts in Settings → Controls. Show or hide key labels in Settings → General.")
            Text("Tile palette").font(.headline)
            Text(ControlAction.tileKeys.map(controls.label).joined(separator: "    "))
                .bold().foregroundStyle(Color.pine)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                pair(.place, .select)
                pair(.erase, .pan)
                pair(.rotateLeft, .rotateRight)
                pair(.nextFit, .previousFit)
                pair(.flip, .inspect)
                Divider()
                pair(.lines, .marks)
                pair(.forced, .inflate)
                pair(.fit, .help)
                pair(.zoomIn, .zoomOut)
                Divider()
                pair(.newTab, .boards)
                pair(.previousTab, .nextTab)
                pair(.open, .save)
                shortcut(controls.label(.export), "Export PDF or SVG", "⌘W", "Close tab")
                Divider()
                shortcut("Space", "Hold to pan", "⌥", "Free placement")
                shortcut("⌘A", "Select all", "Delete", "Remove selection")
                shortcut("⌘X", "Cut", "⌘C", "Copy")
                shortcut("⌘V", "Paste", "Esc", "Cancel")
                shortcut("⌘Z", "Undo", "⇧⌘Z", "Redo")
                shortcut("⌃Tab", "Next tab", "⌃⇧Tab", "Previous tab")
            }.font(.system(size: 12))
            Text("Menu alternatives").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                pair(.menuRotateLeft, .menuRotateRight)
                pair(.menuZoomIn, .menuZoomOut)
                pair(.menuFit, .menuHelp)
            }.font(.system(size: 12))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pair(_ a: ControlAction, _ b: ControlAction) -> some View {
        shortcut(controls.label(a), a.title, controls.label(b), b.title)
    }

    private func shortcut(_ a: String, _ b: String, _ c: String, _ d: String) -> some View {
        GridRow {
            Text(a).bold().foregroundStyle(Color.pine).fixedSize()
            Text(b).frame(width: 174, alignment: .leading)
            Text(c).bold().foregroundStyle(Color.pine).fixedSize()
            Text(d)
        }
    }
}
