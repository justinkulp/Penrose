import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers
import PenroseCore

enum Tool: String, CaseIterable {
    case place = "Place", erase = "Erase", pan = "Pan"
    var icon: String {
        switch self {
        case .place: return "plus.diamond"
        case .erase: return "eraser"
        case .pan: return "hand.raised"
        }
    }
}

// All tabletops travel together, independently of the viewport.
struct Workspace: Codable {
    var version = 1
    var family: Family = .rhombs
    var rhombs = Example.rosette.tiles(.rhombs)
    var kites = Example.sun.tiles(.kites)
    // Missing boards in pre-0.6 files receive a starter patch on first use.
    var octagonal: [Tile]?
    var socolar: [Tile]?
    var squareTriangle: [Tile]?
    var boyleC4: [Tile]?
    var boyleF4: [Tile]?
    var strict = true
    var marks = true

    // Keep the original five boards' shared setting and JSON key.
    private var standardBars = false
    private enum CodingKeys: String, CodingKey {
        case version, family, rhombs, kites, octagonal, socolar, squareTriangle
        case boyleC4, boyleF4, strict, marks, standardBars = "bars"
        case octagonalA1, socolarA1, c4Lines, f4Lines
    }

    private struct Lines: Codable {
        var red = true
        var blue = true
    }
    private var c4Lines: Lines?
    private var f4Lines: Lines?
    private var lines: Lines {
        get {
            switch family {
            case .boyleC4: return c4Lines ?? Lines()
            case .boyleF4: return f4Lines ?? Lines()
            default: return Lines()
            }
        }
        set {
            if family == .boyleC4 { c4Lines = newValue }
            if family == .boyleF4 { f4Lines = newValue }
        }
    }
    var redBars: Bool {
        get { lines.red }
        set { lines.red = newValue }
    }
    var blueBars: Bool {
        get { lines.blue }
        set { lines.blue = newValue }
    }
    var bars: Bool {
        get { family.isBoyle ? redBars || blueBars : standardBars }
        set {
            if family.isBoyle { lines = Lines(red: newValue, blue: newValue) }
            else { standardBars = newValue }
        }
    }

    // Per-board choice. Absent in older documents, which use A1 by default.
    private var octagonalA1: Bool?
    private var socolarA1: Bool?
    var refined: Bool {
        get {
            switch family {
            case .octagonal: return octagonalA1 ?? true
            case .socolar: return socolarA1 ?? true
            default: return false
            }
        }
        set {
            if family == .octagonal { octagonalA1 = newValue }
            if family == .socolar { socolarA1 = newValue }
        }
    }

    mutating func copyDisplay(from other: Workspace) {
        marks = other.marks
        standardBars = other.standardBars
        c4Lines = other.c4Lines
        f4Lines = other.f4Lines
        strict = other.strict
        octagonalA1 = other.octagonalA1
        socolarA1 = other.socolarA1
    }

    func board(_ family: Family) -> [Tile]? {
        switch family {
        case .rhombs: return rhombs
        case .kites: return kites
        case .octagonal: return octagonal
        case .socolar: return socolar
        case .squareTriangle: return squareTriangle
        case .boyleC4: return boyleC4
        case .boyleF4: return boyleF4
        }
    }

    var tiles: [Tile] {
        get { board(family) ?? [] }
        set {
            if family.isBoyle { version = 3 }
            else if !family.isPenrose { version = max(2, version) }
            switch family {
            case .rhombs: rhombs = newValue
            case .kites: kites = newValue
            case .octagonal: octagonal = newValue
            case .socolar: socolar = newValue
            case .squareTriangle: squareTriangle = newValue
            case .boyleC4: boyleC4 = newValue
            case .boyleF4: boyleF4 = newValue
            }
        }
    }

    static func read(_ data: Data) throws -> Workspace {
        let doc = try JSONDecoder().decode(Workspace.self, from: data)
        guard (1...3).contains(doc.version), doc.board(doc.family) != nil else { throw CocoaError(.fileReadUnknown) }
        for family in Family.allCases {
            guard let list = doc.board(family) else { continue }
            var nearby = [SIMD2<Int>: [Tile]]()
            for tile in list {
                guard tile.kind.family == family else { throw CocoaError(.fileReadCorruptFile) }
                let cell = SIMD2(Int(floor(tile.center.x / 3)), Int(floor(tile.center.y / 3)))
                var candidates: [Tile] = []
                for i in -1...1 {
                    for j in -1...1 { candidates += nearby[cell &+ SIMD2(i, j)] ?? [] }
                }
                guard Patch(candidates).check(tile) != .blocked else { throw CocoaError(.fileReadCorruptFile) }
                nearby[cell, default: []].append(tile)
            }
        }
        return doc
    }
}

@MainActor final class Studio: ObservableObject {
    @Published private(set) var document: Workspace
    @Published private(set) var brush: Kind
    @Published private(set) var turn: Int
    @Published private(set) var brushMirrored = false
    var canFlip: Bool { (selected?.kind ?? brush).canMirror }
    var isFlipped: Bool { selected?.mirrored ?? brushMirrored }
    @Published var tool: Tool = .place
    @Published var selection: Int?
    @Published var hint = ""
    @Published var hintIsError = false
    @Published var zoom = 100
    @Published var helpVisible = false
    @Published var showsWelcome = true
    // Index only the newly decided edges. Pointer movement never has to
    // scan all forced moves or repeat the line analysis.
    private(set) var inferredFits = [PenroseCore.Edge: Tile]()
    @Published private(set) var analysis: BoundaryAnalysis? {
        didSet {
            inferredFits.removeAll()
            guard let analysis, analysis.canPlace,
                  !analysis.lineForcedEdges.isEmpty else { return }
            let decided = Set(analysis.lineForcedEdges)
            for tile in analysis.moves {
                for side in tile.edges where decided.contains(side.reversed) {
                    inferredFits[side.reversed] = tile
                }
            }
        }
    }
    @Published private(set) var analysisEnabled = false
    @Published private(set) var inference: AmmannInference = .off
    private var analysisTask: Task<Void, Never>?

    func showAnalysis(_ enabled: Bool, extrapolating mode: AmmannInference = .off) {
        analysisTask?.cancel()
        analysisTask = nil
        analysisEnabled = enabled
        let method = enabled && mode.supports(family) ? mode : .off
        inference = method
        analysis = nil
        guard enabled else { return }
        let input = tiles
        if input.count < 64 {
            analysis = BoundaryAnalysis(input, extrapolating: method)
            return
        }
        // A move, undo, family change or closing the bar invalidates this pass.
        let worker = Task.detached(priority: .userInitiated) {
            BoundaryAnalysis(input, extrapolating: method)
        }
        analysisTask = Task { [weak self] in
            let result = await withTaskCancellationHandler {
                await worker.value
            } onCancel: { worker.cancel() }
            guard !Task.isCancelled else { return }
            self?.analysis = result
        }
    }

    func placeForced(all: Bool) {
        guard let a = analysis, a.canPlace else { return }
        edit(tiles + (all ? a.moves : [a.moves[0]]))
    }

    @Published var statisticsVisible = false
    private(set) var boardRevision = 0

    enum Tip: String { case cycle, pan, examples, decapod }
    private static let tipsKey = "Penrose.completedTips"
    @Published private var completedTips = Set<String>()

    func needsTip(_ tip: Tip) -> Bool {
        preferences.showTips && !completedTips.contains(tip.rawValue)
    }

    func learned(_ tip: Tip) {
        guard !completedTips.contains(tip.rawValue) else { return }
        completedTips.insert(tip.rawValue)
        if savesSession { UserDefaults.standard.set(Array(completedTips), forKey: Self.tipsKey) }
    }

    @Published var holesVisible = false
    @Published var decapodVisible = false
    @Published var operation: PatchOperation?
    @Published var inspection: Tile?
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    let preferences: Preferences
    private var changes: AnyCancellable?
    weak var canvas: TableView?
    private(set) var patch: Patch
    private struct Change {
        let state: Workspace
        let fit: Bool
        let file: Bool
        let source: URL?
    }
    private var undoStack: [Change] = []
    private var redoStack: [Change] = []
    // 0.7 cannot decode these new boards. Leave its last session intact.
    private let restoreKey = "Penrose.table.v3"
    private let savesSession: Bool
    @Published var showingBoards = false
    @Published private(set) var recent: [URL] = []
    @Published private(set) var folder: URL?
    @Published var libraryRevision = 0
    @Published var expandedFolders = Set<URL>()
    @Published private(set) var lastBoard: URL?
    private let recentKey = "Penrose.recent"
    private let folderKey = "Penrose.folder"

    var family: Family { document.family }
    var tiles: [Tile] { document.tiles }
    private var savedGrid: AmmannGrid?
    var displayedGrid: AmmannGrid? {
        guard document.bars, document.refined else { return nil }
        if savedGrid == nil { savedGrid = AmmannGrid(tiles) }
        return savedGrid
    }
    var selected: Tile? {
        guard let i = selection, tiles.indices.contains(i) else { return nil }
        return tiles[i]
    }

    init(restore: Bool = true) {
        preferences = Preferences(restore: restore)
        savesSession = restore
        let defaults = UserDefaults.standard
        let saved = restore ? (defaults.data(forKey: restoreKey) ?? defaults.data(forKey: "Penrose.table.v1")) : nil
        let state = (try? saved.map(Workspace.read)) ?? Workspace()
        document = state
        patch = Patch(state.tiles)
        let kind = state.family.kinds[0]
        brush = kind
        turn = kind.initialTurn
        if restore {
            completedTips = Set(defaults.stringArray(forKey: Self.tipsKey) ?? [])
            let paths = UserDefaults.standard.stringArray(forKey: recentKey) ?? []
            recent = paths.map { URL(fileURLWithPath: $0) }
            folder = UserDefaults.standard.url(forKey: folderKey)
        }
        changes = preferences.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
            self?.canvas?.needsDisplay = true
        }
    }

    private func persist() {
        guard savesSession, let data = try? JSONEncoder().encode(document) else { return }
        UserDefaults.standard.set(data, forKey: restoreKey)
    }

    private func apply(_ state: Workspace, fit: Bool) {
        if showsWelcome { showsWelcome = false }
        let changedFamily = state.family != family
        selection = nil
        savedGrid = nil
        document = state
        patch = Patch(state.tiles)
        boardRevision &+= 1
        if analysisEnabled { showAnalysis(true, extrapolating: changedFamily ? .off : inference) }
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
        if changedFamily {
            brush = family.kinds[0]
            turn = brush.initialTurn
            brushMirrored = false
        }
        persist()
        canvas?.boardChanged(fit: changedFamily || fit)
    }

    private func commit(_ state: Workspace, fit: Bool = false, file: Bool = false) {
        undoStack.append(Change(state: document, fit: fit, file: file, source: lastBoard))
        if undoStack.count > 150 { undoStack.removeFirst() }
        redoStack.removeAll()
        apply(state, fit: fit)
    }

    func edit(_ newTiles: [Tile], fit: Bool = false) {
        guard newTiles != tiles else { return }
        var state = document
        state.tiles = newTiles
        commit(state, fit: fit)
    }

    // Undoing a placement must not change the current rules or overlays.
    private func restore(_ change: Change) {
        var state = change.state
        if !change.file {
            state.copyDisplay(from: document)
        }
        if change.file { lastBoard = change.source }
        apply(state, fit: change.fit)
    }

    func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append(Change(state: document, fit: last.fit, file: last.file, source: lastBoard))
        restore(last)
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(Change(state: document, fit: next.fit, file: next.file, source: lastBoard))
        restore(next)
    }

    func switchTo(_ family: Family) {
        guard self.family != family else { return }
        var state = document
        state.family = family
        if state.board(family) == nil {
            state.tiles = OtherTilings.example(family)
            // Existing v3 boards with no layer keys still open with both patterns.
            if family.isBoyle { state.bars = false }
        }
        tool = .place
        apply(state, fit: true)
    }

    func start(_ example: Example?) {
        if example != nil { learned(.examples) }
        use(.place)
        choose(family.kinds[0])
        edit(example?.tiles(family) ?? [], fit: true)
        canvas?.fit()
    }

    func use(_ newTool: Tool) {
        tool = newTool
        selection = nil
        canvas?.resetInput()
    }

    func choose(_ kind: Kind) {
        guard family == kind.family else { return }
        brush = kind
        turn = kind.initialTurn
        brushMirrored = false
        tool = .place
        selection = nil
        canvas?.refreshBrush()
    }

    func showPatterns(red: Bool, blue: Bool) {
        guard family.isBoyle else { return }
        var state = document
        state.redBars = red
        state.blueBars = blue
        document = state
        persist()
        canvas?.refreshBrush(preserve: true)
    }

    func set(_ flag: WritableKeyPath<Workspace, Bool>, _ value: Bool) {
        document[keyPath: flag] = value
        persist()
        canvas?.refreshBrush(preserve: true)
    }

    func rotate(_ step: Int) {
        if let canvas, canvas.rotateActive(step) { return }
        let period = brush.orientationCount
        turn = (turn + step + period) % period
        tool = .place
        canvas?.refreshBrush()
    }

    func flip() {
        if canvas?.flipMovingTile() == true { return }
        guard canFlip else { return }
        if transformSelection("flip", { Tile($0.kind, at: $0.origin, turn: $0.turn, mirrored: !$0.mirrored) }) { return }
        brushMirrored.toggle()
        tool = .place
        canvas?.refreshBrush()
    }

    /// Flipping a marking is subject to the same contact checks and undo
    /// history as rotating the selected tile.
    func transformSelection(_ action: String, _ transform: (Tile) -> Tile) -> Bool {
        guard let i = selection, let tile = selected else { return false }
        var rest = tiles
        rest.remove(at: i)
        let changed = transform(tile)
        let verdict = Patch(rest).check(changed)
        guard verdict == .legal || (verdict == .mismatch && !document.strict) else {
            hint = verdict == .mismatch ? "Cannot \(action)  ·  The markings would conflict" :
                "No room to \(action)  ·  Drag the tile clear first"
            hintIsError = true
            return true
        }
        rest.insert(changed, at: i)
        edit(rest)
        selection = i
        return true
    }

    func remove(_ index: Int?) {
        guard let i = index, tiles.indices.contains(i) else { return }
        var updated = tiles
        updated.remove(at: i)
        edit(updated)
    }

    func installRhombs(_ tiles: [Tile]) {
        var state = document
        state.family = .rhombs
        state.tiles = tiles
        tool = .place
        showingBoards = false
        commit(state, fit: true)
    }

    func acceptTransform(_ output: [Tile]) {
        guard let kind = output.first?.kind else { return }
        var state = document
        state.family = kind.family
        state.tiles = output
        tool = .place
        commit(state, fit: true)
    }

    func toggleBoards() {
        showingBoards.toggle()
        canvas?.resetInput()
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = folder
        panel.prompt = "Browse"
        if panel.runModal() == .OK, let url = panel.url { browse(url) }
    }

    func browse(_ url: URL) {
        guard url.isFileURL else { return }
        let url = url.resolvingSymlinksInPath()
        if folder != url { expandedFolders.removeAll() }
        folder = url
        showingBoards = true
        if savesSession { UserDefaults.standard.set(url, forKey: folderKey) }
    }

    func clearRecent() {
        recent = []
        if savesSession { UserDefaults.standard.removeObject(forKey: recentKey) }
    }

    private func remember(_ url: URL) {
        let url = url.resolvingSymlinksInPath()
        lastBoard = url
        recent = [url] + recent.filter { $0 != url }.prefix(11)
        libraryRevision += 1
        if savesSession { UserDefaults.standard.set(recent.map(\.path), forKey: recentKey) }
    }

    func saveBoard(_ url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(document).write(to: url, options: .atomic)
        remember(url)
    }

    func export(_ format: FigureExporter.Format) {
        guard !tiles.isEmpty else { return }
        let panel = NSSavePanel()
        let type: UTType = format == .pdf ? .pdf : .svg
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = "Penrose." + (format == .pdf ? "pdf" : "svg")
        panel.title = "Export current patch"
        panel.prompt = "Export"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try FigureExporter.data(tiles, format: format, marks: document.marks,
                                               bars: document.bars, style: preferences.style, refined: document.refined,
                                               redBars: document.redBars, blueBars: document.blueBars)
            try data.write(to: url, options: .atomic)
        } catch { NSAlert(error: error).runModal() }
    }

    func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = folder
        panel.nameFieldStringValue = "Penrose.json"
        panel.title = "Save all boards"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try saveBoard(url)
        } catch { NSAlert(error: error).runModal() }
    }

    func open() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = folder
        panel.title = "Open Penrose boards"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openBoard(url)
    }

    func readBoard(_ url: URL) throws {
        let state = try Workspace.read(Data(contentsOf: url))
        tool = .place
        commit(state, fit: true, file: true)
        remember(url)
    }

    func openBoard(_ url: URL) {
        guard url.isFileURL else { return }
        do { try readBoard(url) } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t open this Penrose file"
            alert.informativeText = "Choose a Penrose JSON file with valid, non-overlapping tiles."
            alert.runModal()
        }
    }
}
