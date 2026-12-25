import SwiftUI
import PenroseCore

/// Check the proposed patch and count its tiles without constructing the rays.
struct DecapodPlan: Sendable {
    static let defaultLength = 8
    static let previewLimit = 20
    let word: String
    let length: Int
    private let filling: [Tile]

    static func validWord(_ word: String) -> Bool {
        word.utf8.count == 10 && word.allSatisfy { $0 == "+" || $0 == "-" }
    }

    static func parseLength(_ text: String) -> Int? {
        let digits = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              let length = Int(digits), Decapod.wormLengths.contains(length) else { return nil }
        return length
    }

    init?(word: String, lengthText: String, filled: Bool) {
        guard Self.validWord(word), let length = Self.parseLength(lengthText) else { return nil }
        self.word = word
        self.length = length
        if filled {
            guard let tiles = Decapod.filling(word) else { return nil }
            filling = tiles
        } else {
            filling = []
        }
    }

    var previewLength: Int { min(length, Self.previewLimit) }

    // Ten rays of three-rhomb cells, plus one joining rhomb per ray.
    var count: Int { 30 * length + 10 + filling.count }

    func tiles(preview: Bool = false) -> [Tile] {
        var patch = Decapod.exterior(word, wormLength: preview ? previewLength : length)
        patch.append(contentsOf: filling)
        return patch
    }
}

struct DecapodSheet: View {
    @ObservedObject var studio: Studio
    @Environment(\.dismiss) private var dismiss
    @State private var input = "++-++--+--"
    @State private var filled = false
    @State private var lengthText = String(DecapodPlan.defaultLength)
    @State private var building = false

    private let presets = [
        ("Cartwheel", "++-++--+--"),
        ("One flip", "-+-++--+--"),
        ("Alternating", "+-+-+-+-+-"),
        ("All positive", "++++++++++")
    ]

    private var valid: Bool { DecapodPlan.validWord(input) }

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
        let plan = DecapodPlan(word: input, lengthText: lengthText, filled: filled)
        VStack(alignment: .leading, spacing: 14) {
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
            HStack(spacing: 22) {
                Group {
                    if let plan {
                        VStack(spacing: 6) {
                            overview(plan.tiles(preview: true))
                            if plan.length > plan.previewLength {
                                Text("Preview shows the first \(plan.previewLength) hexagons on each ray.")
                            } else {
                                Text("10 rays  ·  \(plan.length) hexagons per ray")
                            }
                        }
                        .padding(12).font(.callout).foregroundStyle(Color.quiet)
                    } else if !valid {
                        ContentUnavailableView("Incomplete rim", systemImage: "plusminus",
                            description: Text("Type or paste ten + or − signs."))
                    } else {
                        ContentUnavailableView("Choose a length", systemImage: "ruler",
                            description: Text(lengthHint))
                    }
                }
                .frame(width: 406, height: 416)
                .background(Color.ink.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                controls(inside)
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    if let plan {
                        Text("\(plan.count) rhombs").font(.headline).monospacedDigit()
                    }
                    Text("Replaces the rhomb board. Undo restores it.")
                        .font(.callout).foregroundStyle(Color.quiet)
                }
                Spacer()
                if building { ProgressView().controlSize(.small) }
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Use patch") {
                    guard let plan, !building else { return }
                    building = true
                    Task { @MainActor in
                        let tiles = await Task.detached(priority: .userInitiated) { plan.tiles() }.value
                        studio.installRhombs(tiles)
                        studio.preferences.lifetime.buildDecapod(length: plan.length, cheer: studio.preferences.cheerEnabled)
                        dismiss()
                    }
                }.disabled(plan == nil).keyboardShortcut(.defaultAction)
            }.frame(height: 37)
        }
        .disabled(building).interactiveDismissDisabled(building)
        .padding(22).frame(width: 710)
        .background(Color.shell).foregroundStyle(Color.ink).tint(.pine)
    }

    private var lengthHint: String {
        let range = Decapod.wormLengths
        return "Enter a whole number from \(range.lowerBound) to \(range.upperBound.formatted())."
    }

    private func controls(_ inside: [Tile]?) -> some View {
        let length = DecapodPlan.parseLength(lengthText)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Rim word").font(.headline)
                Spacer()
                Menu("Examples") {
                    ForEach(presets.indices, id: \.self) { i in
                        let (title, word) = presets[i]
                        Button { edit(word) } label: {
                            if input == word { Label(title, systemImage: "checkmark") }
                            else { Text(title) }
                        }
                    }
                }.menuStyle(.borderlessButton).fixedSize()
            }
            HStack {
                TextField("Rim word", text: Binding(get: { input }, set: edit))
                    .textFieldStyle(.roundedBorder).font(.system(size: 17, design: .monospaced))
                    .autocorrectionDisabled()
                IconButton("doc.on.doc", "Copy rim word") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(input, forType: .string)
                }.disabled(!valid)
            }
            ZStack {
                if valid {
                    rim(Decapod.exterior(input) + (filled ? inside ?? [] : []))
                } else {
                    Image(systemName: "plusminus").font(.largeTitle).foregroundStyle(Color.quiet)
                }
            }
            .frame(width: 158, height: 158)
            .background(Color.ink.opacity(0.035)).clipShape(Circle())
            .overlay(Circle().stroke(Color.rule))
            .frame(maxWidth: .infinity)
            HStack {
                Label("Counterclockwise", systemImage: "plus.circle.fill").foregroundStyle(Color.pine)
                Spacer()
                Label("Clockwise", systemImage: "minus.circle.fill")
            }.font(.callout)
            Text(filled ? "Uncheck the filling to edit the signs." :
                 "Read counterclockwise from the red dot. Click any sign to flip it.")
                .font(.callout).foregroundStyle(Color.quiet).lineLimit(2, reservesSpace: true)
            Toggle("Include filling", isOn: $filled)
                .toggleStyle(.checkbox).disabled(inside == nil)
            Divider().padding(.vertical, 3)
            Text("Conway worms").font(.headline)
            HStack(spacing: 5) {
                Text("Length L")
                Spacer()
                TextField("Length L", text: $lengthText)
                    .multilineTextAlignment(.trailing).monospacedDigit()
                    .textFieldStyle(.roundedBorder).frame(width: 78)
                    .foregroundStyle(length == nil ? Color.warning : Color.ink)
                    .accessibilityLabel("Hexagons per ray")
                Stepper("Length L", value: Binding(
                    get: { length ?? DecapodPlan.defaultLength },
                    set: { lengthText = String($0) }
                ), in: Decapod.wormLengths).labelsHidden().disabled(length == nil)
            }
            Text(length == nil ? lengthHint : "2–\(Decapod.wormLengths.upperBound.formatted()) hexagons per ray, including the two in the collar.")
                .font(.callout).foregroundStyle(length == nil ? Color.warning : Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func overview(_ tiles: [Tile]) -> some View {
        let style = studio.preferences.style
        return Canvas { context, size in
            let rotation = CGAffineTransform(rotationAngle: .pi / 10)
            let rings = tiles.map { $0.vertices.map { $0.point.applying(rotation) } }
            let extent = rings.joined().reduce(CGFloat(0)) { max($0, abs($1.x), abs($1.y)) }
            guard extent > 0 else { return }
            let scale = (min(size.width, size.height) - 6) / (2 * extent)
            let width = min(style.outlineWidth, max(0.55, scale * 0.065))
            for (i, ring) in rings.enumerated() {
                var path = Path()
                path.addLines(ring.map {
                    CGPoint(x: size.width / 2 + scale * $0.x, y: size.height / 2 - scale * $0.y)
                })
                path.closeSubpath()
                context.fill(path, with: .color(Color(nsColor: style.color(tiles[i].kind))))
                context.stroke(path, with: .color(.ink), style: StrokeStyle(lineWidth: width, lineJoin: .round))
            }
        }.accessibilityHidden(true)
    }

    // In screen coordinates the start vertex is at the bottom, as in the
    // inspector. The first edge runs up and to the right after the 18° tilt.
    private func rim(_ tiles: [Tile]) -> some View {
        let signs = Array(input), style = studio.preferences.style
        let scale: CGFloat = 35
        let center = CGPoint(x: 79, y: 79)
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
