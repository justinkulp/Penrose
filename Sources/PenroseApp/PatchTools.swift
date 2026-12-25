import SwiftUI
import PenroseCore

enum PatchOperation: String, Identifiable {
    case inflate = "Inflate by φ"
    case convert = "Convert"
    case scaled = "Convert to rhombs (×φ)"
    var id: String { rawValue }
    func title(for family: Family) -> String {
        if self == .inflate { return "Inflate by " + family.scaleLabel }
        guard self == .convert else { return rawValue }
        switch family {
        case .rhombs: return "Convert to kites & darts"
        case .kites: return "Convert to rhombs"
        case .octagonal: return "Convert to Boyle’s C4"
        case .boyleC4: return "Convert to Ammann–Beenker"
        case .socolar: return "Convert to Boyle’s F4"
        case .boyleF4: return "Convert to Socolar"
        case .squareTriangle: return rawValue
        }
    }

    func result(_ input: [Tile]) throws -> [Tile] {
        try preview(input, strict: true).tiles
    }

    func preview(_ input: [Tile], strict: Bool, steps: Int = 1) throws -> (tiles: [Tile], note: String?) {
        if self == .convert, let family = input.first?.kind.family, !family.isPenrose {
            let conversion = try BoyleConversion.convert(input, strict: strict)
            return (AmmannGrid.preservingFit(conversion.tiles), conversion.note)
        }
        let operation: TilingTransform
        switch self {
        case .inflate: return (AmmannGrid.preservingFit(try Inflation.run(input, steps: steps)), nil)
        case .convert: operation = .convert
        case .scaled: operation = .scaled
        }
        return (AmmannGrid.preservingFit(try operation.apply(to: input)), nil)
    }
}

struct PatchActions: View {
    @ObservedObject var studio: Studio
    var body: some View {
        Group {
            if !studio.family.isBoyle {
                Button { studio.operation = .inflate } label: {
                    Label(PatchOperation.inflate.title(for: studio.family) + "…", systemImage: "arrow.up.left.and.arrow.down.right")
                }.keyboardShortcut(studio.preferences.controls.menu(.inflate))
            }
            if studio.family == .kites {
                Button { studio.operation = .scaled } label: {
                    Label("Convert to rhombs (×φ)…", systemImage: "diamond")
                }
            }
            if studio.family != .squareTriangle {
                Button { studio.operation = .convert } label: {
                    Label(PatchOperation.convert.title(for: studio.family) + "…", systemImage: "arrow.triangle.2.circlepath")
                }
            }
        }.disabled(studio.tiles.isEmpty)
        Divider()
        Toggle("Show forced moves and dead ends", isOn: Binding(
            get: { studio.analysisEnabled }, set: { studio.showAnalysis($0) }))
            .keyboardShortcut(studio.preferences.controls.menu(.forced))
        if AmmannInference.all.supports(studio.family) {
            Button("Extend Ammann lines") { studio.showAnalysis(true, extrapolating: .all) }
                .help("Look for extra forced moves by extending lines across gaps")
        }
        if studio.family == .rhombs {
            Button("Extend around defects") { studio.showAnalysis(true, extrapolating: .exterior) }
                .help("Stop Ammann lines at decapods and show where exterior fits collide")
        }
        if !studio.family.isBoyle {
            Divider()
            Button { studio.holesVisible = true } label: {
                Label("Inspect holes…", systemImage: "circle.dashed")
            }.disabled(studio.tiles.isEmpty || studio.isAutoCompleting)
        }
        if studio.family.isPenrose {
            Button { studio.learned(.decapod); studio.decapodVisible = true } label: {
                Label("Build decapod…", systemImage: "seal")
            }
        }
    }
}

struct TransformSheet: View {
    @ObservedObject var studio: Studio
    let operation: PatchOperation
    @Environment(\.dismiss) private var dismiss
    @State var steps = 1
    @State private var preview: Preview?
    @State private var layer = 1
    @State private var red = true
    @State private var blue = true

    private struct Request: Equatable {
        let steps, boardRevision: Int
    }

    private struct Preview {
        let request: Request
        var tiles: [Tile]?
        var note: String?
        var problem: String?
    }

    // Auto Complete may change the source while the sheet is open.
    private var request: Request { Request(steps: steps, boardRevision: studio.boardRevision) }
    private var current: Preview? { preview?.request == request ? preview : nil }
    private var result: [Tile]? { current?.tiles }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(operation == .inflate ? "Inflate patch" : operation.title(for: studio.family))
                    .font(.title2.bold())
                Spacer()
                if result != nil || operation == .inflate {
                    Picker("Show", selection: $layer) {
                        Text("Original").tag(0)
                        Text("Overlay").tag(1)
                        Text("Result").tag(2)
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 236)
                        .disabled(result == nil)
                }
            }
            if operation == .inflate { inflationControls }
            if let result {
                comparison(result)
            } else if operation == .inflate {
                // Keep the stepper in place while checking or displaying a size limit.
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(Color.ink.opacity(0.035))
                    if let problem = current?.problem {
                        Label(problem, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Color.warning).padding(24)
                    } else {
                        ProgressView("Checking the patch…")
                    }
                }.frame(height: 315)
            } else if let problem = current?.problem {
                Text(problem).fixedSize(horizontal: false, vertical: true)
            } else {
                ProgressView("Checking the patch…").frame(maxWidth: .infinity, minHeight: 160)
            }
            if result != nil || operation == .inflate {
                HStack {
                    Text(counts(studio.tiles))
                    if let result {
                        Image(systemName: "arrow.right").foregroundStyle(Color.quiet)
                        Text(counts(result)).foregroundStyle(Color.pine)
                    }
                    if layer == 0 ? studio.family.isBoyle : result?.first?.kind.family.isBoyle == true {
                        Spacer()
                        Toggle("Red lines", isOn: $red).toggleStyle(.checkbox)
                        Toggle("Blue lines", isOn: $blue).toggleStyle(.checkbox)
                    }
                }.font(.system(size: 13, weight: .semibold)).monospacedDigit()
                Text(explanation).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(result == nil && operation != .inflate ? "Close" : "Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if result != nil || operation == .inflate {
                    Button(operation == .inflate ? "Inflate" : "Use converted patch") {
                        guard let result else { return }
                        studio.acceptTransform(result, red: red, blue: blue)
                        dismiss()
                    }.disabled(result == nil).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(23).frame(width: 600).background(Color.shell)
        .task(id: request) { [request] in
            let input = studio.tiles, action = operation, strict = studio.document.strict
            do {
                if action == .inflate { try await Task.sleep(for: .milliseconds(120)) }
                let worker = Task.detached(priority: .userInitiated) {
                    try action.preview(input, strict: strict, steps: request.steps)
                }
                let output = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: { worker.cancel() }
                guard !Task.isCancelled, request == self.request else { return }
                if output.tiles.first?.kind.family.isBoyle == true { layer = 2 }
                preview = Preview(request: request, tiles: output.tiles, note: output.note)
            } catch {
                guard !Task.isCancelled, request == self.request else { return }
                preview = Preview(request: request, problem: error.localizedDescription)
            }
        }
    }

    private var totalScale: CGFloat {
        pow(studio.family.inflation, CGFloat(steps))
    }

    private var scaleLabel: String {
        let base = studio.family.scaleLabel
        guard steps > 1 else { return base }
        let digits = Array("⁰¹²³⁴⁵⁶⁷⁸⁹")
        let exponent = String(String(steps).compactMap(\.wholeNumberValue).map { digits[$0] })
        return (studio.family.isPenrose ? base : "(\(base))") + exponent
    }

    private var inflationControls: some View {
        HStack(spacing: 8) {
            Stepper(value: $steps, in: Inflation.stepRange) {
                HStack(spacing: 6) {
                    Text("Steps")
                    Text(steps.formatted()).fontWeight(.semibold).frame(width: 20, alignment: .trailing)
                }
            }.fixedSize().accessibilityLabel("Inflation steps")
            Spacer()
            Text("Total scale").foregroundStyle(Color.quiet)
            Text("\(scaleLabel) ≈ \(Double(totalScale).formatted(.number.precision(.fractionLength(3))))")
                .fontWeight(.semibold)
        }
        .monospacedDigit()
    }

    private func counts(_ tiles: [Tile]) -> String {
        "\(tiles.count) " + (tiles.count == 1 ? "tile" : "tiles")
    }

    private var explanation: String {
        if operation == .inflate {
            return "The dashed outline shows the original patch at the total scale. Each step adds whole tiles at the rim, so some extend beyond the outline."
        }
        if operation == .scaled {
            return "The original patch is scaled by φ. Each long side becomes the diagonal of a thick rhomb. This replaces the rhomb board. Undo restores it."
        }
        if !studio.family.isPenrose {
            let warning = current?.note.map { $0 + " " } ?? ""
            let dest = result?.first?.kind.family.title ?? "the destination"
            return warning + "This replaces the " + dest + " board. The source stays available. Undo restores both boards."
        }
        let rim = studio.family == .rhombs ? "Boundary half-kites are completed." :
            "Unpaired boundary half-kites are omitted. Darts determine whole thick rhombs."
        return rim + " This replaces the other board. Undo restores it."
    }

    private func comparison(_ result: [Tile]) -> some View {
        let before = studio.tiles
        let toShield = operation == .convert && studio.family == .socolar
        let fromShield = operation == .convert && studio.family == .boyleF4
        let ratio = CGFloat(sqrt((2 + sqrt(3.0)) / 3))
        let factor: CGFloat
        switch operation {
        case .inflate: factor = totalScale
        case .scaled: factor = studio.family.inflation
        case .convert: factor = toShield ? ratio : (fromShield ? 1 / ratio : 1)
        }
        let twist: CGFloat = toShield ? .pi/12 : (fromShield ? -.pi/12 : 0)
        let original = CGAffineTransform(rotationAngle: twist).scaledBy(x: factor, y: factor)
        let red = red, blue = blue
        let beforeBars = (red || blue) && studio.family.isBoyle
        let afterBars = (red || blue) && result.first?.kind.family.isBoyle == true
        let angle = studio.family.angle
        let style = studio.preferences.style
        let layer = layer
        return Canvas { context, size in
            let rotation = CGAffineTransform(rotationAngle: angle)
            var box = CGRect.null
            for (tiles, map) in [(before, original), (result, .identity)] {
                for tile in tiles {
                    for corner in tile.vertices {
                        let p = corner.point.applying(map).applying(rotation)
                        box = box.union(CGRect(origin: p, size: .zero))
                    }
                }
            }
            let s = min((size.width - 42) / box.width, (size.height - 42) / box.height)
            context.withCGContext { g in
                g.translateBy(x: size.width/2 - box.midX * s, y: size.height/2 + box.midY * s)
                g.scaleBy(x: s, y: -s)
                g.rotate(by: angle)
                if layer == 0 {
                    g.concatenate(original)
                    TileArt.draw(before, in: g, scale: s * factor, marks: false, bars: beforeBars,
                                 style: style, redBars: red, blueBars: blue)
                } else {
                    TileArt.draw(result, in: g, scale: s, marks: false, bars: afterBars,
                                 style: style, redBars: red, blueBars: blue)
                    if layer == 1 {
                        let outline = CGMutablePath()
                        for tile in before {
                            outline.addLines(between: tile.vertices.map { $0.point.applying(original) })
                            outline.closeSubpath()
                        }
                        g.setLineJoin(.round)
                        g.setStrokeColor(NSColor.white.withAlphaComponent(0.94).cgColor)
                        g.setLineWidth(3 / s)
                        g.addPath(outline)
                        g.strokePath()
                        g.setLineDash(phase: 0, lengths: [5 / s, 3 / s])
                        g.setStrokeColor(NSColor(srgbRed: 0.55, green: 0.07, blue: 0.24, alpha: 1).cgColor)
                        g.setLineWidth(1.45 / s)
                        g.addPath(outline)
                        g.strokePath()
                    }
                }
            }
        }
        .frame(height: 315).background(Color.ink.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct FitBar: View {
    @ObservedObject var studio: Studio

    var body: some View {
        VStack(spacing: 0) {
            actions
            if studio.inference == .exterior {
                // Reserve the row during background calculations so the
                // board doesn't jump after each round or undo.
                Group {
                    if let info = studio.analysis, let report = info.exterior {
                        legend(info, report)
                    } else {
                        Color.clear
                    }
                }.frame(height: 28)
            }
        }
        .background(Color.shell)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if AmmannInference.all.supports(studio.family) {
                Picker("Force by", selection: Binding(get: { studio.inference }, set: {
                    studio.showAnalysis(true, extrapolating: $0)
                })) {
                    Text("Local only").tag(AmmannInference.off)
                    Text(studio.family.isBoyle ? "Local + both" : "Local + lines").tag(AmmannInference.all)
                    if studio.family == .rhombs {
                        Text("Exterior lines").tag(AmmannInference.exterior)
                    }
                    if studio.family.isBoyle {
                        Text("Local + red").tag(AmmannInference.red)
                        Text("Local + blue").tag(AmmannInference.blue)
                    }
                }
                .labelsHidden().frame(width: 118)
                .help(studio.family == .rhombs
                      ? "Local + lines tests one grid. Exterior lines stop at open decapods and skip conflicting moves."
                      : "Extend Ammann lines across gaps on one grid. Visible lines are independent.")
            }
            Toggle("Auto Complete", isOn: $studio.autoComplete)
                .toggleStyle(.switch).fixedSize()
                .help(studio.isAutoCompleting
                      ? "Turn off Auto Complete to cancel this calculation."
                      : "After each placement, add compatible forced tiles in rounds using the selected rules.")
            if studio.isAutoCompleting {
                ProgressView().controlSize(.small)
                Text("Placing forced tiles…")
                Spacer(minLength: 0)
            } else if let info = studio.analysis {
                let conflict = info.exterior == nil && (info.lineConflict || info.forcedConflict)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { counts(info) }.fixedSize()
                    if !conflict && !studio.completionPaused {
                        VStack(alignment: .leading, spacing: 1) { counts(info) }
                            .font(.system(size: 10.5, weight: .medium))
                            .labelStyle(.titleOnly).minimumScaleFactor(0.7)
                    } else {
                        Color.clear.frame(width: 0)
                    }
                }
                Spacer(minLength: 0)
                if conflict {
                    if info.lineConflict && !info.conflictSites.isEmpty {
                        Button("Line conflict") { studio.nextConflict() }
                            .fixedSize().foregroundStyle(Color.warning)
                            .help("Show the next conflict on the board")
                    } else {
                        Text(info.lineConflict ? "Line conflict" : "Forced moves conflict")
                            .fixedSize().foregroundStyle(Color.warning)
                            .help("These constraints are inconsistent. Automatic placement is paused.")
                    }
                    if studio.family == .rhombs {
                        Button("Try exterior") { studio.showAnalysis(true, extrapolating: .exterior) }.fixedSize()
                    }
                } else {
                    if studio.completionPaused {
                        Text("Paused").fixedSize().foregroundStyle(Color.warning)
                            .help("Auto Complete paused at its safety limit of 128 rounds or 10,000 added tiles. Continue starts another group of rounds with its own Undo.")
                    }
                    Button("Place one") { studio.placeForced(all: false) }.fixedSize().disabled(!info.canPlace)
                    if studio.completionPaused {
                        Button("Continue") { studio.continueCompletion() }.fixedSize()
                    } else {
                        Button("Place all") { studio.placeForced(all: true) }.fixedSize().disabled(!info.canPlace)
                            .help("Place this round of compatible tiles, then recalculate")
                    }
                }
            } else {
                ProgressView().controlSize(.small)
                Text("Checking edges…")
                Spacer()
            }
            Button { studio.showAnalysis(false) } label: {
                Image(systemName: "xmark").frame(width: 20, height: 20)
            }.buttonStyle(.plain).help("Hide forced moves")
        }
        .font(.system(size: 12, weight: .semibold)).controlSize(.small).lineLimit(1)
        .padding(.horizontal, 12).frame(height: 39).background(Color.shell)
    }

    private func legend(_ info: BoundaryAnalysis, _ report: ExteriorReport) -> some View {
        let open = studio.patch.boundary.count - report.rim.count - info.forcedEdges.count - info.blockedEdges.count
        return HStack(spacing: 13) {
            Label(report.cores.count == 1 ? "1 core" : "\(report.cores.count) cores", systemImage: "seal.fill")
                .foregroundStyle(Color(red: 0.60, green: 0.34, blue: 0.04))
                .help("Amber decapods stay empty. Lines on opposite sides are tested separately.")
            Label("\(report.interruptions.count) interrupted", systemImage: "line.diagonal")
                .foregroundStyle(report.interruptions.isEmpty ? Color.quiet : .warning)
                .help("Dashed chords show rim marks that would miss their opposite mark across a decapod.")
            Label("\(report.collisions.count) flagged", systemImage: "square.fill.on.square.fill")
                .foregroundStyle(report.collisions.isEmpty ? Color.quiet : .warning)
                .help("Hatching marks existing or proposed tiles in conflict. Neither side of a conflicting pair is placed automatically.")
            Spacer(minLength: 0)
            Text(open == 1 ? "1 undecided edge" : "\(open) undecided edges")
                .help("These edges have multiple fits this round. Later placements may narrow the choices.")
        }
        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.quiet)
        .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 14).padding(.bottom, 5)
    }

    @ViewBuilder private func counts(_ info: BoundaryAnalysis) -> some View {
        HStack(spacing: 6) {
            Label("\(info.moves.count - info.lineMoves.count) local", systemImage: "plus.circle.fill")
                .foregroundStyle(Color.pine).help("Distinct tiles forced by local contacts")
            if studio.inference != .off {
                Text("+ \(info.lineMoves.count) by lines").foregroundStyle(Color.indigo)
                    .help("Additional tiles forced by straight lines. Indigo marks edges narrowed to one fit.")
            }
        }
        Label("\(info.blockedEdges.count) blocked", systemImage: "xmark.circle.fill")
            .foregroundStyle(info.blockedEdges.isEmpty ? Color.quiet : .warning)
            .help(info.exterior == nil
                  ? "\(info.lineBlockedEdges.count) of these edges lost all their local fits when lines were extended."
                  : "Edges with no fit or a withheld move. \(info.lineBlockedEdges.count) lost every fit to extended lines.")
    }
}
