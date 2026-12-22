import SwiftUI
import PenroseCore

struct DecapodSheet: View {
    @ObservedObject var studio: Studio
    @Environment(\.dismiss) private var dismiss
    @State private var input = "++-++--+--"
    @State private var filled = false

    private let presets = [
        ("Cartwheel", "++-++--+--"),
        ("One flip", "-+-++--+--"),
        ("Alternating", "+-+-+-+-+-"),
        ("All positive", "++++++++++")
    ]

    private var valid: Bool {
        input.utf8.count == 10 && input.allSatisfy { $0 == "+" || $0 == "-" }
    }

    private func edit(_ string: String) {
        // Accept pasted mathematical minus signs and macOS smart dashes.
        input = string.filter { !$0.isWhitespace }
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "--")
        filled = false
    }

    private func flip(_ i: Int) {
        var signs = Array(input)
        guard valid else { return }
        signs[i] = signs[i] == "+" ? "-" : "+"
        edit(String(signs))
    }

    var body: some View {
        let inside = Decapod.filling(input)
        let tiles = Decapod.exterior(input) + (filled ? inside ?? [] : [])
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("Decapod").font(.title2.bold())
                Spacer()
                if !valid {
                    Label("Enter 10 signs", systemImage: "exclamationmark.circle")
                        .foregroundStyle(Color.warning)
                } else if inside == nil {
                    Label("No matching filling", systemImage: "xmark.circle.fill")
                        .foregroundStyle(Color.warning)
                } else {
                    Label("Fillable with 10 rhombs", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.pine)
                }
            }.font(.headline)
            HStack(spacing: 20) {
                ZStack {
                    if valid {
                        preview(tiles)
                    } else {
                        ContentUnavailableView("Incomplete rim", systemImage: "plusminus",
                            description: Text("Type or paste ten + or − signs."))
                    }
                }
                .frame(width: 350, height: 350)
                .background(Color.ink.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                controls
            }
            HStack {
                Toggle("Include filling", isOn: $filled)
                    .toggleStyle(.checkbox).disabled(inside == nil)
                Spacer()
                Text("Replaces the rhomb board. Undo restores it.")
                    .font(.callout).foregroundStyle(Color.quiet)
            }
            Divider()
            HStack {
                if valid { Text("\(tiles.count) rhombs").foregroundStyle(Color.quiet) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Use patch") {
                    studio.installRhombs(tiles)
                    dismiss()
                }.disabled(!valid).keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width: 580)
        .background(Color.shell).foregroundStyle(Color.ink).tint(.pine)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Rim word").font(.headline)
                Spacer()
                IconButton("doc.on.doc", "Copy rim word") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(input, forType: .string)
                }.disabled(!valid)
            }
            TextField("Rim word", text: Binding(get: { input }, set: edit))
                .textFieldStyle(.roundedBorder).font(.system(size: 17, design: .monospaced))
                .autocorrectionDisabled()
            Text("Read counterclockwise from the red dot.")
                .font(.callout).foregroundStyle(Color.quiet)
            VStack(alignment: .leading, spacing: 4) {
                Label("Counterclockwise", systemImage: "plus.circle.fill").foregroundStyle(Color.pine)
                Label("Clockwise", systemImage: "minus.circle.fill")
            }.font(.callout)
            Text(filled ? "Uncheck the filling to edit signs on the rim." : "Click a sign on the rim to reverse its arrow.")
                .font(.callout).foregroundStyle(Color.quiet)
            Divider()
            Text("Examples").font(.headline)
            VStack(spacing: 3) {
                ForEach(presets.indices, id: \.self) { i in
                    let (title, word) = presets[i]
                    let active = word == input
                    Button { edit(word) } label: {
                        HStack {
                            Text(title)
                            Spacer()
                            if active { Image(systemName: "checkmark").font(.caption.bold()) }
                        }
                        .padding(.horizontal, 9).frame(height: 25)
                        .foregroundStyle(active ? Color.pine : Color.ink)
                        .background(active ? Color.mist : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    // In screen coordinates the start vertex is at the bottom, as in the
    // inspector. The first edge runs up and to the right after the 18° tilt.
    private func preview(_ tiles: [Tile]) -> some View {
        let signs = Array(input), style = studio.preferences.style
        let scale: CGFloat = 35
        let center = CGPoint(x: 175, y: 175)
        let radius = scale / (2 * tan(CGFloat.pi / 10))
        func radial(_ i: Int) -> CGPoint {
            let angle = CGFloat(2 * i + 1) * .pi / 10
            return CGPoint(x: sin(angle), y: cos(angle))
        }
        return ZStack {
            Canvas { context, _ in
                context.withCGContext { g in
                    g.translateBy(x: center.x, y: center.y)
                    g.scaleBy(x: scale, y: -scale)
                    g.rotate(by: .pi / 10)
                    TileArt.draw(tiles, in: g, scale: scale, marks: false, bars: false, style: style)
                }
                var arrows = Path()
                for i in signs.indices {
                    let n = radial(i), mid = center + n * radius
                    let d = CGPoint(x: n.y, y: -n.x) * (signs[i] == "+" ? 1 : -1)
                    let tip = mid + d * 10
                    arrows.move(to: mid - d * 10)
                    arrows.addLine(to: tip)
                    arrows.move(to: tip - d * 5 + n * 3.5)
                    arrows.addLine(to: tip)
                    arrows.addLine(to: tip - d * 5 - n * 3.5)
                }
                for (color, width) in [(Color.shell, CGFloat(4.2)), (.ink, 1.9)] {
                    context.stroke(arrows, with: .color(color),
                                   style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                }
                let start = center.y + scale * Vertex.unit(0).timesPhi.point.x
                let dot = Path(ellipseIn: CGRect(x: center.x - 3.5, y: start - 3.5, width: 7, height: 7))
                context.stroke(dot, with: .color(.white), lineWidth: 2)
                context.fill(dot, with: .color(.red))
            }.accessibilityHidden(true)
            if !filled {
                ForEach(signs.indices, id: \.self) { i in
                    let plus = signs[i] == "+"
                    Button { flip(i) } label: {
                        Image(systemName: plus ? "plus" : "minus")
                            .font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 21, height: 21)
                            .background(plus ? Color.pine : Color.ink, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Reverse edge \(i + 1)")
                    .accessibilityLabel("Reverse edge \(i + 1)")
                    .accessibilityValue(plus ? "Counterclockwise" : "Clockwise")
                    .position(center + radial(i) * (radius - 15.5))
                }
            }
        }
    }
}
