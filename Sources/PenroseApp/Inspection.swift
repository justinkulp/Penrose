import SwiftUI
import PenroseCore

/// Count shared vertices once, using the same lattice equality as the board.
struct InspectionSummary: Sendable {
    let counts: [Kind: Int]
    let vertexCount: Int

    init(_ tiles: [Tile]) {
        var counts = [Kind: Int]()
        var vertices = Set<Vertex>()
        for tile in tiles {
            counts[tile.kind, default: 0] += 1
            vertices.formUnion(tile.vertices)
        }
        self.counts = counts
        vertexCount = vertices.count
    }
}

enum InspectionCoordinates {
    static func label(_ index: Int, in family: Family) -> String {
        family.isBoyle ? String(index + 1) : String(UnicodeScalar(65 + index)!)
    }

    private static func row(_ vertex: Vertex) -> String {
        vertex.coefficients.map(String.init).joined(separator: "\t")
    }

    // Keep the single-tile clipboard compatible with existing notebooks.
    static func single(_ tile: Tile) -> String {
        tile.vertices.map(row).joined(separator: "\n")
    }

    // Keep repeated vertices here so each tile's polygon can be reconstructed.
    static func table(_ tiles: [Tile]) -> String {
        var output = "tile\tkind\torder\trotation_degrees\tflipped\tvertex\ta\tb\tc\td"
        for (i, tile) in tiles.enumerated() {
            let family = tile.kind.family
            let prefix = "\n\(i + 1)\t\(tile.kind.rawValue)\t\(family.order)\t\(tile.turn * family.degrees)\t\(tile.mirrored)\t"
            for (j, vertex) in tile.vertices.enumerated() {
                output += prefix + label(j, in: family) + "\t" + row(vertex)
            }
        }
        return output
    }
}

struct Inspector: View {
    let tiles: [Tile]
    let style: TileStyle
    let redBars, blueBars, marks: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var summary: InspectionSummary?
    @State private var copying = false

    var body: some View {
        if tiles.count > 1 {
            HStack(spacing: 0) {
                browser.frame(width: 224)
                Divider()
                detail(tiles[index]).frame(width: 495)
            }
            .frame(height: tiles[0].kind.family.isBoyle ? 542 : 476)
            .task {
                let input = tiles
                let result = await Task.detached(priority: .userInitiated) { InspectionSummary(input) }.value
                if !Task.isCancelled { summary = result }
            }
        } else if let tile = tiles.first {
            detail(tile)
        }
    }

    private var browser: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(tiles.count) tiles selected").font(.headline)
                if let summary {
                    Text("\(summary.vertexCount) distinct vertices").foregroundStyle(Color.quiet)
                    ForEach(tiles[0].kind.family.kinds, id: \.self) { kind in
                        if let count = summary.counts[kind] {
                            HStack {
                                Circle().fill(Color(nsColor: style.color(kind)))
                                    .frame(width: 9, height: 9)
                                Text(kind.title)
                                Spacer()
                                Text(count.formatted()).monospacedDigit()
                            }
                        }
                    }
                } else {
                    Text("Counting vertices…").foregroundStyle(Color.quiet)
                }
            }.padding(18).foregroundStyle(Color.ink)
            Divider()
            let selection = Binding<Int?>(get: { index }, set: { if let value = $0 { index = value } })
            List(tiles.indices, id: \.self, selection: selection) { i in
                let tile = tiles[i]
                HStack(spacing: 5) {
                    Text(String(i + 1)).font(.caption).opacity(0.8)
                    Text(tile.kind.title)
                    if tile.mirrored {
                        Image(systemName: "arrow.left.and.right").accessibilityLabel("Flipped")
                    }
                    Spacer(minLength: 0)
                    Text("\(tile.turn * tile.kind.family.degrees)°")
                }
                .monospacedDigit().lineLimit(1).padding(.vertical, 2)
                .tag(i)
            }
            .accessibilityLabel("Selected tiles in board order")
            .listStyle(.plain).scrollContentBackground(.hidden)
        }
        .background(Color.pine.opacity(0.04))
    }

    private func detail(_ tile: Tile) -> some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 16) {
                Miniature(tiles: [tile], angle: tile.kind.family.isPenrose ? 18 : 0,
                          normalized: !tile.kind.family.isBoyle, style: style,
                          redBars: tile.kind.family.isBoyle && redBars,
                          blueBars: tile.kind.family.isBoyle && blueBars,
                          edgeMarks: tile.kind.family.isBoyle && marks)
                    .frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 5) {
                    if tiles.count > 1 {
                        Text("Tile \(index + 1) of \(tiles.count)").font(.caption.bold()).foregroundStyle(Color.pine)
                    }
                    Text(tile.poseTitle + (tile.kind.family == .rhombs ? " rhomb" : ""))
                        .font(.title2.bold())
                    Text("Rotation \(tile.turn * tile.kind.family.degrees)°   ·   \(tile.kind.family.title)")
                        .foregroundStyle(Color.quiet)
                }
            }
            Divider()
            Text("Vertices in the basis (1, ζ, ζ², ζ³),  ζ = exp(iπ/\(tile.kind.family.order / 2))").font(.headline)
            if tiles.count > 1 || tile.kind.family.isBoyle {
                ScrollView([.horizontal, .vertical]) {
                    coordinates(tile).fixedSize()
                }
                .id(index)
                .frame(height: tiles.count > 1 ? nil : min(275, CGFloat(tile.edges.count + 1) * 27))
            } else {
                coordinates(tile)
            }
            let start = InspectionCoordinates.label(0, in: tile.kind.family)
            Text("Counterclockwise from \(start). Angles are relative to the lattice, drawn \(tile.kind.family.isPenrose ? 18 : 0)° above horizontal.")
                .font(.caption).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(tiles.count > 1 ? "Copy this tile’s coordinates" : "Copy coordinates") {
                    copy(InspectionCoordinates.single(tile))
                }.disabled(copying)
                if tiles.count > 1 {
                    Button(copying ? "Copying…" : "Copy all") { copying = true }
                        .disabled(copying)
                        .help("Copy all selected tiles as tab-separated rows with tile numbers, species, orientations and vertex coefficients.")
                        .task(id: copying) {
                            guard copying else { return }
                            let input = tiles
                            let text = await Task.detached(priority: .userInitiated) {
                                InspectionCoordinates.table(input)
                            }.value
                            guard !Task.isCancelled else { return }
                            copy(text)
                            copying = false
                        }
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(minWidth: 420, idealWidth: 465).foregroundStyle(Color.ink)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func coordinates(_ tile: Tile) -> some View {
        let edges = tile.edges
        let symbols = tile.boyleArrows
        let keys = tile.kind.family.hasA1Markings
            ? AmmannGrid(placed: [tile]).decorations[0].arrows.map { arrow in
                arrow.socolarKey.map { $0 * 30 } ?? (arrow.vertexDirection * 45 / 2)
            } : []
        return Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
            GridRow {
                Text("Vertex"); Text("Coefficients"); Text("Outgoing edge")
                if !keys.isEmpty { Text("Key").help("Rotation of the complete vertex key, including sectors outside this tile") }
            }.font(.caption.bold()).foregroundStyle(Color.quiet)
            ForEach(edges.indices, id: \.self) { i in
                let edge = edges[i]
                GridRow {
                    Text(InspectionCoordinates.label(i, in: tile.kind.family))
                    Text(edge.a.coefficients.map(String.init).joined(separator: ", ")).monospaced()
                    if tile.kind.family.isPenrose {
                        Text(edgeLabel(edge.tag, family: tile.kind.family))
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
                    if keys.indices.contains(i) { Text("\(keys[i])°").monospacedDigit() }
                }
            }
        }.textSelection(.enabled)
    }

    private func edgeLabel(_ tag: Int, family: Family) -> String {
        if family == .kites {
            return (abs(tag) == 1 ? "Long  " : "Short  ") + (tag > 0 ? "T → H" : "H → T")
        }
        return (abs(tag) == 1 ? "Single  " : "Double  ") + (tag > 0 ? "→" : "←")
    }
}
