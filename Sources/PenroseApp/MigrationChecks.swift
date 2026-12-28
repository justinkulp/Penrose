#if DEBUG
import AppKit
import PenroseCore

@MainActor func checkBoardMigration(in folder: URL, require: (Bool, String) -> Void) throws {
    let source = folder.appendingPathComponent("Before.json")
    let destination = folder.appendingPathComponent("After.json")
    let model = Studio(restore: false)
    let initial = model.document
    let initialID = model.activeTabID
    func fixture(_ board: Workspace, _ version: Int, fixed: Bool?) throws -> Data {
        var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(board)) as! [String: Any]
        obj["version"] = version
        obj["fixedA1"] = fixed
        return try JSONSerialization.data(withJSONObject: obj)
    }
    func openQuietly(_ studio: Studio, _ url: URL) throws {
        try studio.readBoard(url) { _ in
            require(false, "Lossless reads must not ask for migration")
            return .alertSecondButtonReturn
        }
    }

    for version in 1...3 {
        let data = try fixture(initial, version, fixed: nil)
        try data.write(to: source)
        try openQuietly(model, source)
        let copy = model.activeTabID
        require(model.document.migration?.fromVersion == version && model.lastBoard == nil &&
                model.tabItems.last?.isDirty == false && model.tabItems.last?.title == "Before",
                "Quiet protected import for exact format \(version)")
        model.selectTab(initialID)
        try openQuietly(model, source)
        require(model.tabCount == 2 && model.activeTabID == copy, "Reuse the unchanged protected tab")
        model.closeTab(copy)
        let bytes = try Data(contentsOf: source)
        require(bytes == data && model.activeTabID == initialID && model.tabCount == 1,
                "Close an unchanged import without a second dialog")
    }
    let raw = OtherTilings.example(.socolar)
    let registered = AmmannGrid.preservingFit(raw)
    var board = Workspace()
    board.family = .socolar
    board.tiles = registered
    let before = try fixture(board, 3, fixed: true)
    try before.write(to: source)
    try openQuietly(model, source)
    require(model.tabCount == 2 && model.lastBoard == nil && model.tabItems.last?.isDirty == false &&
            model.document.migration?.socolarRotations == 0 && model.tiles == registered,
            "Open a protected copy with every stored registration intact")
    let imported = model.activeTabID
    model.remove(0)
    require(model.tabItems.last?.isDirty == true, "An edit to the copy enables the save prompt")
    try openQuietly(model, source)
    require(model.tabCount == 3 && model.activeTabID != imported && model.tiles == registered,
            "Opening the original leaves independently edited tabs intact")
    model.closeTab(model.activeTabID)
    model.selectTab(imported)
    model.undo()
    require(model.tiles == registered && model.tabItems.last?.isDirty == false,
            "Undo returns to the unchanged imported board")
    do {
        try model.saveBoard(source)
        require(false, "Cannot replace the original file")
    } catch BoardError.original {}
    try model.saveBoard(destination)
    let legacy = try model.document.legacyCopy()
    let compatibleURL = folder.appendingPathComponent("Compatible.json")
    try legacy.write(to: compatibleURL)
    let freshExport = Studio(restore: false)
    try openQuietly(freshExport, compatibleURL)
    let exact = try Workspace.read(legacy)
    let header = try Workspace.decode(Data(contentsOf: destination))
    require(freshExport.document == exact && header.version == Workspace.currentVersion,
            "A new compatibility export opens quietly while Save As writes the current format")
    require(exact == model.document, "The exported 0.9.5 file retains all stored registrations")
    let protectedTab = WorkspaceTab(exact, protectedSource: compatibleURL)
    require(!protectedTab.needsSaveOnClose, "Unedited copy matches the original on disk")
    try fixture(initial, 3, fixed: true).write(to: compatibleURL)
    require(protectedTab.needsSaveOnClose, "Protect a copy after replacing its original on disk")
    try FileManager.default.moveItem(at: compatibleURL, to: folder.appendingPathComponent("Moved copy.json"))
    require(protectedTab.needsSaveOnClose, "Protect a copy when its original has moved")
    let original = try Data(contentsOf: source)
    let reopened = Studio(restore: false)
    try reopened.readBoard(destination) { _ in
        require(false, "A saved migration must not prompt again")
        return .alertSecondButtonReturn
    }
    require(original == before && reopened.document == model.document && !reopened.tabItems.last!.isDirty,
            "Save As and reopening preserve both workspaces")
    for family in [Family.octagonal, .socolar] {
        board.family = family
        let free = OtherTilings.example(family)
        let fixed = AmmannGrid.preservingFit(free)
        let mixed = free.indices.map { $0.isMultiple(of: 2) ? free[$0] : fixed[$0] }
        for flag in [nil, false, true] as [Bool?] {
            board.tiles = mixed
            let a = try Workspace.read(fixture(board, 3, fixed: flag))
            board.tiles = Array(mixed.reversed())
            let b = try Workspace.read(fixture(board, 3, fixed: flag))
            if flag != true {
                require((try? a.legacyCopy()) == nil, "Never hide unresolved import history in a legacy export")
            }
            require(a.tiles == mixed && a.tiles == Array(b.tiles.reversed()),
                    "Reversing a legacy mixed file preserves each physical tile · " + family.title)
        }
    }
    try fixture(board, 3, fixed: false).write(to: source)
    let oldActive = reopened.activeTabID
    let oldRecent = reopened.recent
    var prompted = false
    try reopened.readBoard(source) { alert in
        prompted = true
        require(alert.messageText.contains("markings") && alert.informativeText.contains("cannot be verified") &&
                alert.buttons.map(\.title) == ["Use Rotations in Copy", "Cancel"] &&
                alert.buttons.last?.keyEquivalent == "\r", "Missing registrations require an explicit decision")
        return .alertSecondButtonReturn
    }
    require(prompted && reopened.activeTabID == oldActive && reopened.recent == oldRecent && reopened.tabCount == 2,
            "Cancel preserves the active tab and Recents")
    try reopened.readBoard(source) { _ in .alertFirstButtonReturn }
    require(reopened.tabItems.last?.isDirty == true && reopened.document.migration?.needsRotationChoice == true,
            "Explicit rotation adoption stays unsaved")
    try openQuietly(reopened, source)
    require(reopened.tabCount == 3, "Do not repeat a decision for an unchanged open copy")
    try fixture(board, 999, fixed: true).write(to: source)
    do {
        try reopened.readBoard(source)
        require(false, "Refuse a future schema")
    } catch BoardError.unsupported(999) {}
    let future = try Data(contentsOf: source)
    do {
        try reopened.saveBoard(source)
        require(false, "Cannot overwrite a future board")
    } catch BoardError.unsupported(999) {}
    let onDisk = try Data(contentsOf: source)
    let replaced = WorkspaceTabItem(id: UUID(), title: "Changed on disk", url: source, isDirty: false)
    let detached = WorkspaceTab(restoring: replaced, snapshot: initial)
    require(future == onDisk && detached?.item.url == nil && detached?.item.isDirty == true &&
            detached?.document == initial, "Recover the snapshot without affecting the newer file")

    guard let marked = Tile.socolarFace(on: Tile(.dodecSquare), signs: [-1,-1,1,1], keys: [6,5,10,3]) else {
        require(false, "Construct the extended Socolar square")
        return
    }
    var full = Workspace()
    full.family = .socolar
    full.tiles = [marked]
    let restoredFull = try Workspace.read(full.encoded())
    require((try? full.legacyCopy()) == nil, "Never erase extended Socolar keys for a legacy export")
    let pretendOld = try fixture(full, 3, fixed: true)
    require(marked.hasExplicitSocolarMarks && restoredFull == full && (try? Workspace.read(pretendOld)) == nil,
            "Preserve explicit sectors in format 4 and refuse a mislabeled legacy document")
    let pivot = marked.vertices[1]
    var turn = restoredFull.tiles[0]
    for _ in 0..<12 { turn = turn.rotatedAround(pivot, by: 1) }
    require(turn == marked && turn.socolarSectors == marked.socolarSectors,
            "A full turn around a copied corner preserves the printed sectors")
    let invalid = try fixture(board, 4, fixed: nil)
    require((try? Workspace.read(invalid)) == nil, "Missing modern metadata cannot trigger a legacy refit")

    // Earlier multi-tab autosaves remain in a separate defaults namespace.
    let suite = "Penrose.Migration." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let item = WorkspaceTabItem(id: UUID(), title: "Unsaved", url: source, isDirty: true)
    let key = "Penrose.tabs.v1." + item.id.uuidString
    let entry = try JSONSerialization.data(withJSONObject: [
        "item": JSONSerialization.jsonObject(with: JSONEncoder().encode(item)),
        "document": JSONSerialization.jsonObject(with: before)
    ])
    defaults.set(entry, forKey: key)
    defaults.set(try JSONSerialization.data(withJSONObject: ["ids": [item.id.uuidString],
        "selected": item.id.uuidString] as [String: Any]), forKey: "Penrose.tabs.v1")
    let order = defaults.data(forKey: "Penrose.tabs.v1")!
    let skippedID = UUID()
    defaults.set(try JSONSerialization.data(withJSONObject: ["ids": [skippedID.uuidString, item.id.uuidString],
        "selected": skippedID.uuidString] as [String: Any]), forKey: "Penrose.tabs.v1")
    let partial = try TabSession(defaults).earlierCopies()
    require(partial.skipped == [1] && partial.tabs.count == 1 && partial.selected == 0 &&
            partial.tabs[0].document.tiles == registered, "One lost tab leaves the other recoverable")
    defaults.set(order, forKey: "Penrose.tabs.v1")
    let session = Studio(restore: false, tabDefaults: defaults)
    session.importEarlierSession(onLaunch: true) { _ in .alertFirstButtonReturn }
    let restored = Studio(restore: false, tabDefaults: defaults)
    require(restored.lastBoard == nil && restored.tiles == registered && restored.tabItems.last?.isDirty == true &&
            defaults.data(forKey: key) == entry && !restored.hasEarlierSession,
            "Earlier unsaved tab survives migration and relaunch without changing its snapshot")

    let current = "Penrose.tabs.v2"
    let priorIndex = defaults.data(forKey: current)!
    let lastKey = current + "." + restored.activeTabID.uuidString
    let corrupted = Data("incomplete session".utf8)
    defaults.set(corrupted, forKey: lastKey)
    let store = TabSession(defaults)
    let usable = store.load()
    let backup = defaults.dictionaryRepresentation().first { $0.key.hasPrefix(current + ".recovery.") }?.value as? [String:Data]
    require(usable.tabs.count == 1 && backup?["order"] == priorIndex && backup?[lastKey] == corrupted &&
            store.takeRecoveryNotice() && !store.takeRecoveryNotice(),
            "Retain readable tabs and back up an unreadable snapshot before replacing its index")
}
#endif
