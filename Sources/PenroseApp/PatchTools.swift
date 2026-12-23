import SwiftUI
import PenroseCore

enum PatchOperation: String, Identifiable {
    case inflate = "Inflate by φ"
    case convert = "Convert"
    case scaled = "Convert to rhombs (×φ)"
    var id: String { rawValue }
    func title(for family: Family) -> String {
        if self == .inflate { return "Inflate by " + family.scaleLabel }
        return self != .convert ? rawValue : "Convert to " + (family == .rhombs ? "kites & darts" : "rhombs")
    }
    func result(_ input: [Tile]) throws -> [Tile] {
        let operation: TilingTransform
        switch self {
        case .inflate: operation = .inflate
        case .convert: operation = .convert
        case .scaled: operation = .scaled
        }
        return try operation.apply(to: input)
    }
}

struct PatchActions: View {
    @ObservedObject var studio: Studio
    var body: some View {
        Group {
            if !studio.family.isBoyle {
                Button { studio.operation = .inflate } label: {
                    Label(PatchOperation.inflate.title(for: studio.family) + "…", systemImage: "arrow.up.left.and.arrow.down.right")
                }.keyboardShortcut("i", modifiers: [.shift, .command])
            }
            if studio.family == .kites {
                Button { studio.operation = .scaled } label: {
                    Label("Convert to rhombs (×φ)…", systemImage: "diamond")
                }
            }
            if studio.family.isPenrose {
                Button { studio.operation = .convert } label: {
                    Label(PatchOperation.convert.title(for: studio.family) + "…", systemImage: "arrow.triangle.2.circlepath")
                }
            }
        }.disabled(studio.tiles.isEmpty)
        if !studio.family.isBoyle { Divider() }
        Toggle("Show forced moves and dead ends", isOn: Binding(
            get: { studio.analysis != nil }, set: { studio.showAnalysis($0) }))
            .keyboardShortcut("g", modifiers: [.command])
        if !studio.family.isBoyle {
            Divider()
            Button { studio.holesVisible = true } label: {
                Label("Inspect holes…", systemImage: "circle.dashed")
            }.disabled(studio.tiles.isEmpty)
        }
        if studio.family.isPenrose {
            Button { studio.decapodVisible = true } label: {
                Label("Build decapod…", systemImage: "seal")
            }
        }
    }
}

struct TransformSheet: View {
    @ObservedObject var studio: Studio
    let operation: PatchOperation
    @Environment(\.dismiss) private var dismiss
    @State private var result: [Tile]?
    @State private var problem: String?
    @State private var layer = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(operation.title(for: studio.family)).font(.title2.bold())
                Spacer()
                if result != nil {
                    Picker("Show", selection: $layer) {
                        Text("Original").tag(0)
                        Text("Overlay").tag(1)
                        Text("Result").tag(2)
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 236)
                }
            }
            if let result {
                comparison(result)
                HStack {
                    Text(counts(studio.tiles))
                    Image(systemName: "arrow.right").foregroundStyle(Color.quiet)
                    Text(counts(result)).foregroundStyle(Color.pine)
                }.font(.system(size: 13, weight: .semibold)).monospacedDigit()
                Text(explanation).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            } else if let problem {
                Text(problem).fixedSize(horizontal: false, vertical: true)
            } else {
                ProgressView("Checking the patch…").frame(maxWidth: .infinity, minHeight: 160)
            }
            HStack {
                Spacer()
                Button(result == nil ? "Close" : "Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                if let result {
                    Button(operation == .inflate ? "Inflate" : "Use converted patch") {
                        studio.acceptTransform(result)
                        dismiss()
                    }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(23).frame(width: 600).background(Color.shell)
        .task {
            let input = studio.tiles, action = operation
            do {
                result = try await Task.detached(priority: .userInitiated) { try action.result(input) }.value
            } catch { problem = error.localizedDescription }
        }
    }

    private func counts(_ tiles: [Tile]) -> String {
        "\(tiles.count) " + (tiles.count == 1 ? "tile" : "tiles")
    }

    private var explanation: String {
        if operation == .inflate {
            return "The dashed outline shows the original patch scaled by \(studio.family.scaleLabel). Whole tiles complete the rim, so some extend beyond the outline."
        }
        if operation == .scaled {
            return "The original patch is scaled by φ. Each long side becomes the diagonal of a thick rhomb. This replaces the rhomb board. Undo restores it."
        }
        let rim = studio.family == .rhombs ? "Boundary half-kites are completed." :
            "Unpaired boundary half-kites are omitted. Darts determine whole thick rhombs."
        return rim + " This replaces the other board. Undo restores it."
    }

    private func comparison(_ result: [Tile]) -> some View {
        let before = studio.tiles
        let factor: CGFloat = operation != .convert ? studio.family.inflation : 1
        let angle = studio.family.angle
        let style = studio.preferences.style
        let layer = layer
        return Canvas { context, size in
            let rotation = CGAffineTransform(rotationAngle: angle)
            var box = CGRect.null
            for (tiles, multiplier) in [(before, factor), (result, 1.0)] {
                for tile in tiles {
                    for corner in tile.vertices {
                        let p = (corner.point * multiplier).applying(rotation)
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
                    g.scaleBy(x: factor, y: factor)
                    TileArt.draw(before, in: g, scale: s * factor, marks: false, bars: false, style: style)
                } else {
                    TileArt.draw(result, in: g, scale: s, marks: false, bars: false, style: style)
                    if layer == 1 {
                        let outline = CGMutablePath()
                        for tile in before {
                            outline.addLines(between: tile.vertices.map { $0.point * factor })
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
    let info: BoundaryAnalysis
    var body: some View {
        HStack(spacing: 10) {
            Label("\(info.moves.count) forced", systemImage: "checkmark.circle.fill")
                .foregroundStyle(Color.pine).help("Distinct tiles that are the only local fit on an edge")
            Label("\(info.blockedEdges.count) blocked", systemImage: "xmark.circle.fill")
                .foregroundStyle(info.blockedEdges.isEmpty ? Color.quiet : .warning)
                .help("Exposed edges with no match in Strict mode")
            Divider().frame(height: 16)
            if info.forcedConflict {
                Text("Forced moves conflict").foregroundStyle(Color.warning)
            } else {
                Button("Place one") { studio.placeForced(all: false) }.disabled(info.moves.isEmpty)
                Button("Place all") { studio.placeForced(all: true) }.disabled(info.moves.isEmpty)
                    .help("Place this round of forced tiles, then recalculate")
            }
            Button { studio.showAnalysis(false) } label: {
                Image(systemName: "xmark").frame(width: 20, height: 20)
            }.buttonStyle(.plain).help("Hide local fits")
        }
        .font(.system(size: 12, weight: .semibold)).controlSize(.small)
        .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 9)
        .background(Color.shell, in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.rule).allowsHitTesting(false))
        .shadow(color: .black.opacity(0.07), radius: 5, y: 2)
        .padding(10)
    }
}
