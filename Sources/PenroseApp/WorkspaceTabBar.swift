import AppKit
import SwiftUI

/// Workbench observes Studio. Capture just the values that affect the strip
/// so pointer and canvas updates don't invalidate every tab.
@MainActor struct WorkspaceTabBar: View {
    private let studio: Studio
    private let items: [WorkspaceTabItem]
    private let activeID: UUID
    private let newTabKey: String
    private let selectionCount: Int
    private let style: TileStyle
    @State private var drag: TabDrag?

    init(studio: Studio) {
        self.studio = studio
        items = studio.tabItems
        activeID = studio.activeTabID
        newTabKey = studio.preferences.controls.label(.newTab)
        selectionCount = studio.selectedIndices.count
        style = studio.preferences.style
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                // Reserve the same space even when idle so a drag never shifts the tabs.
                let available = proxy.size.width - ClusterBadge.width - 31
                let layout = TabStripLayout(items: items, activeID: activeID, available: available)
                ScrollViewReader { reader in
                    HStack(spacing: 0) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 0) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                    tab(item, index: index, widths: layout.widths)
                                        .id(item.id)
                                }
                            }
                        }
                        .onChange(of: layout, initial: true) { reader.scrollTo(activeID) }
                        if layout.overflow {
                            Menu {
                                ForEach(items) { item in
                                    Button {
                                        studio.selectTab(item.id)
                                        reader.scrollTo(item.id)
                                    } label: {
                                        let title = item.title + (item.isDirty ? "  •" : "")
                                        if item.id == activeID { Label(title, systemImage: "checkmark") }
                                        else { Text(title) }
                                    }
                                }
                            } label: {
                                Image(systemName: "chevron.down").frame(width: 27, height: 30)
                            }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                            .accessibilityLabel("All tabs").help("All tabs")
                        }
                        ClusterBadge(indicator: studio.clusterIndicator, style: style, selectionCount: selectionCount)
                            .frame(width: ClusterBadge.width, alignment: .trailing)
                        IconButton("plus", "New tab  \(newTabKey)") { studio.newTab() }
                    }
                }
            }
            .padding(.horizontal, 6).frame(height: 34)
            Color.rule.frame(height: 1)
        }
        .background(Color.ink.opacity(0.05))
        .onChange(of: items.map(\.id)) { drag = nil }
    }

    private func tab(_ item: WorkspaceTabItem, index: Int, widths: [CGFloat]) -> some View {
        let width = widths[index]
        let lifted = drag?.id == item.id
        let active = activeID == item.id
        return HStack(spacing: 0) {
            TabCloseButton(item: item) { studio.closeTab(item.id) }
            Text(item.title)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .lineLimit(1).truncationMode(.middle)
                .foregroundStyle(active ? Color.pine : .ink)
                .padding(.trailing, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    TabHitTarget(id: item.id, select: { studio.selectTab(item.id) },
                                 duplicate: { studio.duplicateTab(item.id) }) { dx, finished in
                        let move = TabDrag(id: item.id, from: index, dx: dx, widths: widths)
                        if finished {
                            drag = nil
                            if move.to != index { studio.moveTab(item.id, to: move.to) }
                        } else { drag = move }
                    }
                }
                .help(item.url?.path ?? item.title)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.title + (item.isDirty ? ", unsaved changes" : ""))
                .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { studio.selectTab(item.id) }
                .accessibilityAction(named: "Duplicate Tab") { studio.duplicateTab(item.id) }
        }
        .padding(.horizontal, 4).frame(width: width - 4, height: 27)
        .background {
            if active || lifted {
                RoundedRectangle(cornerRadius: 6).fill(Color.shell)
                    .shadow(color: .black.opacity(0.16), radius: lifted ? 3 : 1, y: 1)
            } else {
                Color.rule.frame(width: 1, height: 16)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(width: width, height: 34)
        .offset(x: drag?.offset(for: index) ?? 0)
        .zIndex(lifted ? 1 : 0)
    }
}

/// Give a long selected name extra room before shrinking its neighbors.
/// Track its position too, so a reorder or Save As scrolls the whole tab into view.
private struct TabStripLayout: Equatable {
    let activeID: UUID
    let activeIndex: Int?
    let available: CGFloat
    let widths: [CGFloat]
    var overflow: Bool { widths.reduce(0, +) > available + 0.5 }

    init(items: [WorkspaceTabItem], activeID: UUID, available: CGFloat) {
        self.activeID = activeID
        self.available = available
        activeIndex = items.firstIndex { $0.id == activeID }
        func ordinary(_ proposed: CGFloat) -> CGFloat { min(216, max(116, proposed)) }
        var selected = ordinary(available / CGFloat(max(1, items.count)))
        if let activeIndex {
            let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
            let text = (items[activeIndex].title as NSString).size(withAttributes: [.font: font])
            // Close button, balancing inset, padding and a few points for text rounding.
            let desired = ceil(text.width) + 56
            let limit = items.count == 1 ? available : available * 0.55
            selected = max(selected, min(desired, limit, 480))
        }
        let other = ordinary((available - selected) / CGFloat(max(1, items.count - 1)))
        widths = items.map { $0.id == activeID ? selected : other }
    }
}

private struct TabCloseButton: View {
    let item: WorkspaceTabItem
    let close: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: close) {
            ZStack {
                if item.isDirty && !hovered {
                    Circle().fill(Color.pine).frame(width: 7, height: 7)
                } else {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(hovered ? Color.ink : .quiet)
                }
            }
            .frame(width: 20, height: 20)
            .background(hovered ? Color.ink.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }
        .accessibilityLabel("Close \(item.title)").help("Close \(item.title)")
    }
}

/// Preview the gap as adjacent centers are crossed. The model order stays
/// fixed until mouse-up, so a tab's origin can't shift during the drag.
private struct TabDrag {
    let id: UUID
    let from: Int
    let to: Int
    let dx: CGFloat
    let width: CGFloat

    init(id: UUID, from: Int, dx: CGFloat, widths: [CGFloat]) {
        self.id = id
        self.from = from
        width = widths[from]
        // The lifted edge crosses each neighbor's midpoint. Each neighbor
        // slides by the width of the lifted tab to leave a gap for the drop.
        let step = dx < 0 ? -1 : 1
        var distance: CGFloat = 0
        var destination = from
        for index in stride(from: from + step, to: step < 0 ? -1 : widths.count, by: step) {
            if abs(dx) >= distance + widths[index] / 2 { destination = index }
            distance += widths[index]
            if distance >= abs(dx) { break }
        }
        self.dx = CGFloat(step) * min(abs(dx), distance)
        to = destination
    }

    func offset(for index: Int) -> CGFloat {
        if index == from { return dx }
        if from < index && index <= to { return -width }
        if to <= index && index < from { return width }
        return 0
    }
}

private struct TabHitTarget: NSViewRepresentable {
    let id: UUID
    let select: () -> Void
    let duplicate: () -> Void
    let slide: (CGFloat, Bool) -> Void

    func makeNSView(context: Context) -> WorkspaceTabHitView { WorkspaceTabHitView(self) }
    func updateNSView(_ view: WorkspaceTabHitView, context: Context) { view.target = self }
}

/// Track locally, leaving file drops to Workbench and window dragging to the header.
final class WorkspaceTabHitView: NSView {
    fileprivate var target: TabHitTarget
    var tabID: UUID { target.id }
    private var start: CGFloat?
    private var dragging = false

    fileprivate init(_ target: TabHitTarget) {
        self.target = target
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError("Programmatic tab") }
    override var mouseDownCanMoveWindow: Bool { false }

    // Use document coordinates, independent of the floating tab and inclusive
    // of any horizontal scrolling while the button is held down.
    private func x(_ event: NSEvent) -> CGFloat {
        enclosingScrollView?.documentView?.convert(event.locationInWindow, from: nil).x ?? event.locationInWindow.x
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let item = menu.addItem(withTitle: "Duplicate Tab", action: #selector(duplicate), keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: "plus.square.on.square", accessibilityDescription: nil)
        return menu
    }

    @objc private func duplicate() { target.duplicate() }

    override func rightMouseDown(with event: NSEvent) {
        start = nil
        if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        start = x(event)
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start, dragging || abs(x(event) - start) >= 4 else { return }
        dragging = true
        _ = enclosingScrollView?.documentView?.autoscroll(with: event)
        target.slide(x(event) - start, false)
    }

    override func mouseUp(with event: NSEvent) {
        guard let start else { return }
        self.start = nil
        if dragging { target.slide(x(event) - start, true) }
        else if bounds.contains(convert(event.locationInWindow, from: nil)) { target.select() }
        dragging = false
    }
}
