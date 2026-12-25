import SwiftUI
import PenroseCore

struct HolePane: View {
    @ObservedObject var studio: Studio
    @Environment(\.dismiss) var dismiss
    @State private var holes: [Hole] = []
    @State private var revision = 0
    @State private var index = 0
    @State private var answer: FillResult?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Holes").font(.title2.bold())
                Spacer()
                if holes.count > 1 {
                    Button { select(index - 1) } label: { Image(systemName: "chevron.left") }
                        .disabled(index == 0 || busy)
                    Text("\(index + 1) of \(holes.count)").monospacedDigit()
                    Button { select(index + 1) } label: { Image(systemName: "chevron.right") }
                        .disabled(index == holes.count - 1 || busy)
                }
            }
            if holes.indices.contains(index) {
                let hole = holes[index]
                picture(hole).frame(height: 260)
                    .background(Color.ink.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
                Text("\(hole.edges.count) edges  ·  Counterclockwise from the red dot").font(.headline)
                ScrollView(.horizontal) {
                    Text(hole.word).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                        .fixedSize().padding(.bottom, 5)
                }.frame(height: 32)
                if studio.family == .rhombs {
                    Text("A–E mark single arrows and a–e double arrows on the five lattice axes. ⁻¹ means the walk opposes the arrow.")
                        .foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                }
                if busy { ProgressView("Searching for a filling…").controlSize(.small) }
                else if let answer {
                    let marked = studio.family.hasA1Markings
                    switch answer {
                    case .filled(let fill):
                        Text((marked ? "Unique marked fill" : "Local fill found") + "  ·  \(fill.count) " + (fill.count == 1 ? "tile" : "tiles"))
                            .foregroundStyle(Color.pine)
                    case .impossible:
                        Text(marked ? "No filling matches the fixed arrows, keys, A1 lines and vertex stars."
                                    : "No strict filling exists with this rim fixed.")
                            .foregroundStyle(Color.warning)
                    case .inconclusive:
                        Text(marked ? "A unique marked filling could not be verified. The hole may have several solutions, contain an island or exceed the search limits."
                                    : "Unresolved. The hole contains an island or exceeds the search limits.")
                            .foregroundStyle(Color.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack {
                    Button("Copy word") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(hole.word, forType: .string)
                    }
                    Spacer()
                    close
                    if case .filled(let fill) = answer {
                        Button("Place fill") {
                            studio.placeHoleFill(fill, for: revision)
                            dismiss()
                        }.keyboardShortcut(.defaultAction)
                    } else if answer == nil {
                        Button("Find fill") { solve(hole) }
                            .disabled(busy).keyboardShortcut(.defaultAction)
                    }
                }
            } else {
                Text("No simple closed hole found. Use Erase to lift an interior tile, then inspect the gap.").fixedSize(horizontal: false, vertical: true)
                HStack { Spacer(); close }
            }
        }
        .padding(22).frame(width: 536).background(Color.shell)
        .onAppear {
            revision = studio.boardRevision
            holes = HoleSolver.holes(in: studio.tiles)
        }
        .onChange(of: studio.boardRevision) { _, _ in dismiss() }
    }

    private var close: some View {
        Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
    }

    private func select(_ value: Int) { index = value; answer = nil }

    private func solve(_ hole: Hole) {
        busy = true
        let board = studio.tiles
        Task {
            answer = await Task.detached(priority: .userInitiated) { hole.solve(against: board) }.value
            busy = false
        }
    }

    private func picture(_ hole: Hole) -> some View {
        let tiles = studio.tiles, style = studio.preferences.style
        let answer = answer
        return Canvas { context, size in
            let angle = studio.family.angle
            let rotation = CGAffineTransform(rotationAngle: angle)
            let points = hole.edges.map { $0.a.point }
            var box = CGRect.null
            for p in points { box = box.union(CGRect(origin: p.applying(rotation), size: .zero)) }
            let scale = min(size.width / (box.width + 2.2), size.height / (box.height + 1.5))
            context.withCGContext { c in
                c.translateBy(x: size.width/2 - box.midX * scale, y: size.height/2 + box.midY * scale)
                c.scaleBy(x: scale, y: -scale)
                c.rotate(by: angle)
                c.saveGState()
                c.setAlpha(0.52)
                c.beginTransparencyLayer(auxiliaryInfo: nil)
                TileArt.draw(tiles, in: c, scale: scale, marks: true, bars: studio.family.hasA1Markings, style: style)
                c.endTransparencyLayer()
                c.restoreGState()
                if case .filled(let fill) = answer {
                    TileArt.draw(fill, in: c, scale: scale, marks: true, bars: studio.family.hasA1Markings, style: style)
                }
                c.setLineJoin(.round)
                c.setStrokeColor(NSColor(srgbRed: 0, green: 0.36, blue: 0.31, alpha: 1).cgColor)
                c.setLineWidth(2.5 / scale)
                c.addLines(between: points)
                c.closePath()
                c.strokePath()
                let r = 5 / scale, p = points[0]
                c.setFillColor(NSColor.systemRed.cgColor)
                c.fillEllipse(in: CGRect(x: p.x-r, y: p.y-r, width: 2*r, height: 2*r))
            }
        }.clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
