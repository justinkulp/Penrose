import Foundation
import PenroseCore

struct WorkspaceTabItem: Identifiable, Equatable, Codable {
    let id: UUID
    var title: String
    var url: URL?
    var isDirty: Bool
    // Session-only guard. A migrated tab has no writable association with the source.
    var protectedSource: URL?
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
         id: UUID = UUID(), dirty: Bool = false, protectedSource: URL? = nil) {
        document = state
        baseline = dirty ? nil : state
        item = WorkspaceTabItem(id: id, title: url?.deletingPathExtension().lastPathComponent ?? title,
                                url: url, isDirty: dirty, protectedSource: protectedSource)
    }

    // Prefer disk changes for clean files. If the file moved or is no
    // longer readable, preserve the local copy and protect it on close.
    convenience init?(restoring item: WorkspaceTabItem, snapshot: Workspace) {
        // Recover the autosave detached if the disk file disappeared or
        // was replaced by something this version cannot safely overwrite.
        let saved = item.url.flatMap { url -> Workspace? in
            guard url.isFileURL, let raw = try? Workspace.decode(Data(contentsOf: url)),
                  raw.version == Workspace.currentVersion else { return nil }
            return try? raw.validated()
        }
        let disk = item.isDirty ? nil : saved
        guard snapshot.version == Workspace.currentVersion,
              let state = disk ?? (try? snapshot.validated()) else { return nil }
        let detach = item.url != nil && saved == nil
        let dirty = item.url == nil ? item.isDirty : saved != state
        self.init(state, title: item.title, url: detach ? nil : item.url, id: item.id, dirty: dirty,
                  protectedSource: detach ? item.url : item.protectedSource)
        if dirty { baseline = saved }
    }

    // A quiet import can be discarded only while the same original still
    // exists. The user might have moved or replaced it since opening the tab.
    var needsSaveOnClose: Bool {
        if item.isDirty { return true }
        guard item.url == nil, let source = item.protectedSource else { return false }
        guard source.isFileURL, let original = try? Workspace.read(Data(contentsOf: source)) else { return true }
        return original != document
    }

    func markSaved(at url: URL) {
        item.title = url.deletingPathExtension().lastPathComponent
        item.url = url
        item.isDirty = false
        baseline = document
    }
}

/// Keep the order separate so switching or moving a tab never serializes
/// the boards. Earlier session keys stay intact.
@MainActor struct TabSession {
    private let defaults: UserDefaults
    private let key = "Penrose.tabs.v2"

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

    var hasPreviousSession: Bool {
        !defaults.bool(forKey: key + ".imported") &&
            ["Penrose.tabs.v1", "Penrose.table.v3", "Penrose.table.v1"].contains { defaults.data(forKey: $0) != nil }
    }

    var shouldOfferImport: Bool { hasPreviousSession && !defaults.bool(forKey: key + ".offered") }
    func rememberOffer(imported: Bool) {
        defaults.set(true, forKey: key + ".offered")
        if imported { defaults.set(true, forKey: key + ".imported") }
    }

    // Read a snapshot, including unsaved changes, without writing into the old session.
    func earlierCopies() throws -> (tabs: [WorkspaceTab], selected: Int, skipped: [Int]) {
        let old = "Penrose.tabs.v1"
        if let data = defaults.data(forKey: old) {
            let order = try JSONDecoder().decode(Order.self, from: data)
            var tabs = [WorkspaceTab]()
            var selected = 0
            var skipped = [Int]()
            var seen = Set<UUID>()
            for (index, id) in order.ids.enumerated() {
                guard seen.insert(id).inserted,
                      let data = defaults.data(forKey: old + "." + id.uuidString),
                      let entry = try? JSONDecoder().decode(Entry.self, from: data),
                      entry.item.id == id, entry.item.url?.isFileURL != false,
                      let doc = try? entry.document.validated() else {
                    skipped.append(index + 1)
                    continue
                }
                if id == order.selected { selected = tabs.count }
                tabs.append(WorkspaceTab(doc, title: entry.item.title + " (migrated)", dirty: true,
                                         protectedSource: entry.item.url))
            }
            guard !tabs.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            return (tabs, selected, skipped)
        }
        guard let data = defaults.data(forKey: "Penrose.table.v3") ?? defaults.data(forKey: "Penrose.table.v1") else {
            throw CocoaError(.fileReadUnknown)
        }
        let doc = try Workspace.read(data)
        return ([WorkspaceTab(doc, title: "Recovered workspace", dirty: true)], 0, [])
    }

    // Keep the original bytes together even if the surviving tabs are
    // subsequently edited or closed. Never reuse this key on a later failure.
    private func preserve(index: Data, ids: [UUID]?) {
        var snapshot = ["order": index]
        let prefix = key + "."
        let keys = ids?.map { prefix + $0.uuidString } ?? defaults.dictionaryRepresentation().keys.filter {
            $0.hasPrefix(prefix) && UUID(uuidString: String($0.dropFirst(prefix.count))) != nil
        }
        for name in keys { snapshot[name] = defaults.data(forKey: name) }
        defaults.set(snapshot, forKey: key + ".recovery." + UUID().uuidString)
        defaults.set(true, forKey: key + ".recoveryNotice")
    }

    func takeRecoveryNotice() -> Bool {
        let name = key + ".recoveryNotice"
        guard defaults.bool(forKey: name) else { return false }
        defaults.removeObject(forKey: name)
        return true
    }

    func load() -> (tabs: [WorkspaceTab], active: WorkspaceTab) {
        let decoder = JSONDecoder()
        let index = defaults.data(forKey: key)
        if let data = index, let order = try? decoder.decode(Order.self, from: data) {
            var seen = Set<UUID>()
            var refreshed = [WorkspaceTab]()
            let tabs = order.ids.compactMap { id -> WorkspaceTab? in
                guard seen.insert(id).inserted,
                      let data = defaults.data(forKey: key + "." + id.uuidString),
                      let entry = try? decoder.decode(Entry.self, from: data),
                      entry.item.id == id, entry.item.url?.isFileURL != false,
                      let tab = WorkspaceTab(restoring: entry.item, snapshot: entry.document) else { return nil }
                if tab.document != entry.document || tab.item != entry.item { refreshed.append(tab) }
                return tab
            }
            if tabs.count != order.ids.count || tabs.isEmpty {
                preserve(index: data, ids: order.ids)
                if let first = tabs.first {
                    record(tabs, selected: tabs.first(where: { $0.item.id == order.selected })?.item.id ?? first.item.id)
                }
            }
            for tab in refreshed { write(tab) }
            if let active = tabs.first(where: { $0.item.id == order.selected }) ?? tabs.first {
                return (tabs, active)
            }
        } else if let index {
            preserve(index: index, ids: nil)
        }

        let tab = WorkspaceTab(Workspace())
        write(tab)
        record([tab], selected: tab.item.id)
        return ([tab], tab)
    }
}
