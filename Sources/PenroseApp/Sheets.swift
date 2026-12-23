import SwiftUI
import PenroseCore

struct Inspector: View {
    let tile: Tile
    let style: TileStyle
    let redBars, blueBars, marks: Bool
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 16) {
                Miniature(tiles: [tile], angle: tile.kind.family.isPenrose ? 18 : 0,
                          normalized: !tile.kind.family.isBoyle, style: style,
                          redBars: tile.kind.family.isBoyle && redBars,
                          blueBars: tile.kind.family.isBoyle && blueBars,
                          edgeMarks: tile.kind.family.isBoyle && marks)
                    .frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 5) {
                    Text(tile.poseTitle + (tile.kind.family == .rhombs ? " rhomb" : ""))
                        .font(.title2.bold())
                    Text("Rotation \(tile.turn * tile.kind.family.degrees)°   ·   \(tile.kind.family.title)")
                        .foregroundStyle(Color.quiet)
                }
            }
            Divider()
            Text("Vertices in the basis (1, ζ, ζ², ζ³),  ζ = exp(iπ/\(tile.kind.family.order / 2))").font(.headline)
            if tile.kind.family.isBoyle {
                ScrollView {
                    coordinates.frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: min(275, CGFloat(tile.edges.count + 1) * 27))
            } else {
                coordinates
            }
            let start = tile.kind.family.isBoyle ? "1" : "A"
            Text("Counterclockwise from \(start). Angles are relative to the lattice, drawn \(tile.kind.family.isPenrose ? 18 : 0)° above horizontal.")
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

    private var coordinates: some View {
        let edges = tile.edges
        let symbols = tile.boyleArrows
        return Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
            GridRow {
                Text("Vertex"); Text("Coefficients"); Text("Outgoing edge")
            }.font(.caption.bold()).foregroundStyle(Color.quiet)
            ForEach(edges.indices, id: \.self) { i in
                let edge = edges[i]
                GridRow {
                    Text(tile.kind.family.isBoyle ? String(i + 1) : String(UnicodeScalar(65 + i)!))
                    Text(edge.a.coefficients.map(String.init).joined(separator: ", ")).monospaced()
                    if tile.kind.family.isPenrose {
                        Text(edgeLabel(edge.tag))
                    } else {
                        let angle = 360 * Double(edge.direction) / Double(edge.directionOrder)
                        let degrees = angle.formatted(.number.precision(.fractionLength(0...1))) + "°"
                        if symbols.indices.contains(i) {
                            let mark = symbols[i]
                            let arrow = String(repeating: mark.tag < 0 ? "←" : "→", count: abs(mark.tag))
                            Text("\(degrees) · \(String(describing: mark.ink)) \(arrow)")
                        } else {
                            Text(degrees)
                        }
                    }
                }
            }
        }.textSelection(.enabled)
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
            ScrollView { instructions }.frame(height: 430)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }.font(.system(size: 13)).lineSpacing(2).padding(25).frame(width: 535).foregroundStyle(Color.ink)
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pick a tile, then click to place it. Hover over an open edge to preview a fit. Press Tab to cycle fits. Scroll cycling is optional in Settings (⌘,). Hold Option for free placement.")
            Text("Pan with the scrollbars or hold Space while dragging or scrolling, even over a placement choice. Press F to fit all tiles.")
            Text("Drag a tile to move it. Click to select it, then rotate or delete it. Right-click to inspect exact coordinates. Dragging a tile off the board cancels the move.")
            Divider()
            Text("Matching rules").font(.headline)
            Text("Rhomb arrows must agree in direction and number. For kites and darts, dots meet dots and rings meet rings. Ammann–Beenker, Socolar and square–triangle use local vertex stars.")
            Text("Press A for lines. On Penrose boards, the five colors show the five directions of one pattern. On Ammann–Beenker and Socolar, click the line name to choose the Boyle–Steinhardt A1 grid.")
            Text("Boyle-Steinhardt C4 and F4 have separate vertex tiles. Press M for edge markings and A for the two patterns. Strict checks both patterns even when hidden. Match every shared segment, including its color and arrow direction.")
            Text("Use Flip beside the rotation controls to mirror a C4 or F4 marking on the brush or a selected tile. Tab cycles through all available fits, including flipped pieces.")
            Text("Strict checks new contacts locally. A matched patch can still reach a dead end. Defect allows conflicting marks and shows them in red. Both modes reject overlaps and partial edge contacts.")
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 8) {
                shortcut("1 – 6", "Choose a tile", "P / E / H", "Place / Erase / Pan")
                shortcut("R / ⇧R", "Turn left / right", "Scroll / Tab", "Next fit")
                shortcut("A / M", "Lines / Marks", "I", "Inspect selection")
                shortcut("Space + drag", "Pan", "F", "Fit tiles")
                shortcut("⌘Z / ⇧⌘Z", "Undo / Redo", "⌘N", "Clear current board")
            }.font(.system(size: 12))
            Text("Each tile set keeps its own board. Use ⌘S to save a copy and ⌘O to open it. ⌘B toggles the folder browser. File → Export saves the current patch as PDF or SVG.")
                .foregroundStyle(Color.quiet)
        }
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
