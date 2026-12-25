import Foundation
import PenroseCore

struct WorkspaceTabItem: Identifiable, Equatable, Codable {
    let id: UUID
    var title: String
    var url: URL?
    var isDirty: Bool
}

/// Documents own their undo history. The single canvas lends its editing
/// controls and viewport to whichever document is in front.
@MainActor final class WorkspaceTab {
    struct Editor {
        let tool: Tool
        let brush: Kind
        let turn: Int
        let mirrored: Bool
        let selection: IndexSet
        let groupPivot: Vertex?
        let viewport: TableView.Viewport?
        let analysis: Bool
        let inference: AmmannInference
        let autoComplete: Bool
    }

    struct Change {
        let state: Workspace
        let fit: Bool
        let includeDisplay: Bool
    }

    var editor: Editor?
    var undo: [Change] = []
    var redo: [Change] = []
    private(set) var item: WorkspaceTabItem
    private var baseline: Workspace?
    var document: Workspace {
        didSet { item.isDirty = document != baseline }
    }

    init(_ state: Workspace, title: String = "Untitled", url: URL? = nil,
         id: UUID = UUID(), dirty: Bool = false) {
        document = state
        baseline = dirty ? nil : state
        item = WorkspaceTabItem(id: id, title: url?.deletingPathExtension().lastPathComponent ?? title,
                                url: url, isDirty: dirty)
    }

    // Prefer disk changes for clean files. If the file moved or is no
    // longer readable, preserve the local copy and protect it on close.
    convenience init?(restoring item: WorkspaceTabItem, snapshot: Workspace) {
        let saved = item.url.flatMap { try? Workspace.read(Data(contentsOf: $0)) }
        let disk = item.isDirty ? nil : saved
        guard let state = disk ?? (try? snapshot.validated()) else { return nil }
        let dirty = item.url == nil ? item.isDirty : saved != state
        self.init(state, title: item.title, url: item.url, id: item.id, dirty: dirty)
        if dirty { baseline = saved }
    }

    func markSaved(at url: URL) {
        item.title = url.deletingPathExtension().lastPathComponent
        item.url = url
        item.isDirty = false
        baseline = document
    }
}

/// Keep the order separate so switching or moving a tab never serializes
/// the boards. The public JSON format and older single-table autosave stay intact.
@MainActor struct TabSession {
    private let defaults: UserDefaults
    private let key = "Penrose.tabs.v1"

    init(_ defaults: UserDefaults) { self.defaults = defaults }

    private struct Order: Codable {
        let ids: [UUID]
        let selected: UUID
    }
    private struct Entry: Codable {
        let item: WorkspaceTabItem
        let document: Workspace
    }

    func write(_ tab: WorkspaceTab) {
        let entry = Entry(item: tab.item, document: tab.document)
        if let data = try? JSONEncoder().encode(entry) {
            defaults.set(data, forKey: key + "." + tab.item.id.uuidString)
        }
    }

    func record(_ tabs: [WorkspaceTab], selected: UUID) {
        let order = Order(ids: tabs.map { $0.item.id }, selected: selected)
        if let data = try? JSONEncoder().encode(order) {
            defaults.set(data, forKey: key)
        }
    }

    func remove(_ id: UUID) {
        defaults.removeObject(forKey: key + "." + id.uuidString)
    }

    func load() -> (tabs: [WorkspaceTab], active: WorkspaceTab) {
        let decoder = JSONDecoder()
        if let data = defaults.data(forKey: key), let order = try? decoder.decode(Order.self, from: data) {
            var seen = Set<UUID>()
            let tabs = order.ids.compactMap { id -> WorkspaceTab? in
                guard seen.insert(id).inserted,
                      let data = defaults.data(forKey: key + "." + id.uuidString),
                      let entry = try? decoder.decode(Entry.self, from: data),
                      entry.item.id == id, entry.item.url?.isFileURL != false,
                      let tab = WorkspaceTab(restoring: entry.item, snapshot: entry.document) else { return nil }
                if tab.document != entry.document || tab.item != entry.item { write(tab) }
                return tab
            }
            if let active = tabs.first(where: { $0.item.id == order.selected }) ?? tabs.first {
                return (tabs, active)
            }
        }

        let legacy = defaults.data(forKey: "Penrose.table.v3") ?? defaults.data(forKey: "Penrose.table.v1")
        let state = try? legacy.map(Workspace.read)
        let tab = WorkspaceTab(state ?? Workspace(), dirty: state != nil)
        write(tab)
        record([tab], selected: tab.item.id)
        return ([tab], tab)
    }
}
