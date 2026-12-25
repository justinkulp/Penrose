import SwiftUI
import PenroseCore

/// Transient state shared by tabs. Rotating a preview never rotates the clipboard.
@MainActor final class ClusterIndicator: ObservableObject {
    @Published private(set) var clipboard: [Tile] = []
    @Published private var operation: (tiles: [Tile], action: String)?

    var active: [Tile] { operation?.tiles ?? [] }
    var action: String? { operation?.action }
    var tiles: [Tile] { operation?.tiles ?? clipboard }

    func setClipboard(_ tiles: [Tile]) { clipboard = tiles }

    func setActive(_ tiles: [Tile], action: String) {
        operation = tiles.isEmpty ? nil : (tiles, action)
    }

    func clearActive() {
        if operation != nil { operation = nil }
    }
}

@MainActor struct ClusterBadge: View {
    static let width: CGFloat = 169
    @ObservedObject var indicator: ClusterIndicator
    let style: TileStyle
    let selectionCount: Int

    var body: some View {
        let tiles = indicator.tiles
        HStack(spacing: 6) {
            if let family = tiles.first?.kind.family {
                ClusterPreview(tiles: tiles, family: family, action: indicator.action, style: style)
                    .equatable()
            } else if selectionCount > 0 {
                Label("\(selectionCount.formatted()) selected", systemImage: "square.dashed")
                    .foregroundStyle(Color.quiet)
                    .help("Drag a selected tile to move the selection. ⌘X cuts and ⌘C copies.")
            }
            if !tiles.isEmpty || selectionCount > 0 {
                Color.rule.frame(width: 1, height: 18)
            }
        }
        .font(.system(size: 11.5, weight: .medium)).monospacedDigit()
        .lineLimit(1).padding(.leading, 4)
    }
}

/// Selection and pointer updates should neither recount nor redraw the copied patch.
private struct ClusterPreview: View, Equatable {
    let tiles: [Tile]
    let family: Family
    let action: String?
    let style: TileStyle

    var body: some View {
        let count = tiles.count == 1 ? "1 tile" : "\(tiles.count.formatted()) tiles"
        let label = "\(action ?? "Clipboard") · \(count)"
        let detail = details
        HStack(spacing: 5) {
            Miniature(tiles: tiles, angle: family.isPenrose ? 18 : 0, style: style)
                .frame(width: 32, height: 24)
            Text(label).minimumScaleFactor(0.83)
        }
        .foregroundStyle(action == nil ? Color.ink : Color.pine)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label).accessibilityValue(detail)
        .help(label + "\n" + detail)
    }

    private var details: String {
        let counts = tiles.reduce(into: [Kind: Int]()) { $0[$1.kind, default: 0] += 1 }
        let kinds = family.kinds.compactMap { kind in
            counts[kind].map { "\(kind.title) × \($0.formatted())" }
        }
        return family.title + "\n" + kinds.joined(separator: "  ·  ")
    }
}
