import SwiftUI
import PenroseCore

struct Inspector: View {
    let tile: Tile
    let style: TileStyle
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 16) {
                Miniature(tiles: [tile], normalized: true, style: style).frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 5) {
                    Text(tile.kind.title + (tile.kind.family == .rhombs ? " rhomb" : ""))
                        .font(.title2.bold())
                    Text("Rotation \(tile.turn * 36)°   ·   \(tile.kind.family == .rhombs ? "P3" : "P2")")
                        .foregroundStyle(Color.quiet)
                }
            }
            Divider()
            Text("Vertices in the basis (1, ζ, ζ², ζ³),  ζ = exp(iπ/5)").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                GridRow {
                    Text("Vertex"); Text("Coefficients"); Text("Outgoing edge")
                }.font(.caption.bold()).foregroundStyle(Color.quiet)
                ForEach(0..<4) { i in
                    let edge = tile.edges[i]
                    GridRow {
                        Text(["A","B","C","D"][i])
                        Text(edge.a.coefficients.map(String.init).joined(separator: ", ")).monospaced()
                        Text(edgeLabel(edge.tag))
                    }
                }
            }.textSelection(.enabled)
            Text("Counterclockwise from A. Angles are relative to the lattice, drawn 18° above horizontal.")
                .font(.caption).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Copy coordinates") {
                    let text = tile.vertices.map { $0.coefficients.map(String.init).joined(separator: "\t") }.joined(separator: "\n")
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(minWidth: 420, idealWidth: 465).foregroundStyle(Color.ink)
    }

    private func edgeLabel(_ tag: Int) -> String {
        if tile.kind.family == .kites {
            return (abs(tag) == 1 ? "Long  " : "Short  ") + (tag > 0 ? "T → H" : "H → T")
        }
        return (abs(tag) == 1 ? "Single  " : "Double  ") + (tag > 0 ? "→" : "←")
    }
}

struct Guide: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Using the tabletop").font(.title2.bold())
            Text("Pick a tile, then click to place it. Hover over an open edge to preview a fit. Press Tab to cycle fits. Scroll cycling is optional in Settings (⌘,). Hold Option for free placement.")
            Text("Drag a tile to move it. Click to select it, then rotate or delete it. Right-click to inspect exact coordinates. Dragging a tile off the board cancels the move.")
            Divider()
            Text("Matching rules").font(.headline)
            Text("Rhomb arrows must agree in direction and number. For kites and darts, solid dots (H) meet solid dots and rings (T) meet rings. Hiding these marks keeps the rules in force.")
            Text("Strict checks new contacts locally. A matched patch can still reach a dead end. Defect allows conflicting marks and shows them in red. Both modes reject overlaps and partial edge contacts.")
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 8) {
                shortcut("1 / 2", "Choose a tile", "P / E / H", "Place / Erase / Pan")
                shortcut("R / ⇧R", "Turn left / right", "Scroll / Tab", "Next fit")
                shortcut("A / M", "Lines / Marks", "I", "Inspect selection")
                shortcut("Space + drag", "Pan", "F", "Fit tiles")
                shortcut("⌘Z / ⇧⌘Z", "Undo / Redo", "⌘N", "Clear current board")
            }.font(.system(size: 12))
            Text("Each tile set keeps its own board. Use ⌘S to save a copy and ⌘O to open it. ⌘B toggles the folder browser. File → Export saves the current patch as PDF or SVG.")
                .foregroundStyle(Color.quiet)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }.font(.system(size: 13)).lineSpacing(2).padding(25).frame(width: 535).foregroundStyle(Color.ink)
    }

    private func shortcut(_ a: String, _ b: String, _ c: String, _ d: String) -> some View {
        GridRow {
            Text(a).bold().foregroundStyle(Color.pine)
            Text(b)
            Text(c).bold().foregroundStyle(Color.pine)
            Text(d)
        }
    }
}
