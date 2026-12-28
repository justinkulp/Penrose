import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers
import PenroseCore

enum Tool: String, CaseIterable {
    case place = "Place", select = "Select", erase = "Erase", pan = "Pan"
    var icon: String {
        switch self {
        case .place: return "plus.diamond"
        case .select: return "rectangle.dashed"
        case .erase: return "eraser"
        case .pan: return "hand.raised"
        }
    }
}

// All tabletops travel together, independently of the viewport.
struct Workspace: Codable, Equatable {
    static let currentVersion = 4
    private(set) var version = Self.currentVersion
    // No filenames or local paths travel with a shared board.
    private(set) var migration: Migration?
    struct Migration: Codable, Equatable {
        let fromVersion: Int
        let octagonalRotations: Int
        let socolarRotations: Int
        var needsRotationChoice: Bool { octagonalRotations > 0 || socolarRotations > 0 }
    }
    // The original board itself is the evidence. Never synthesize it from the
    // preview or silently reuse this record after either board has changed.
    struct Conversion: Codable, Equatable {
        let source: Family
        let target: Family
        let omitted: [Int]
        let shift: Vertex
        let partial: Bool
        func includes(_ f: Family) -> Bool { source == f || target == f }
        func valid(in doc: Workspace) -> Bool {
            let pair = Set([source, target])
            guard (pair == [.boyleC4, .octagonal] || pair == [.boyleF4, .socolar]),
                  shift.order == source.order, shift.coefficients.allSatisfy({ $0.magnitude <= 1 << 48 }),
                  let input = doc.board(source), !input.isEmpty, doc.board(target)?.isEmpty == false,
                  omitted.allSatisfy({ input.indices.contains($0) }) else { return false }
            return true
        }
    }
    var octagonalConversion: Conversion?
    var dodecagonalConversion: Conversion?
    var currentConversion: Conversion? {
        [octagonalConversion, dodecagonalConversion].compactMap { $0 }.first { $0.includes(family) }
    }

    var family: Family = .rhombs
    var rhombs = Example.rosette.tiles(.rhombs)
    var kites = Example.sun.tiles(.kites)
    // Missing boards in pre-0.6 files receive a starter patch on first use.
    var octagonal: [Tile]?
    var socolar: [Tile]?
    // A nil tile registration now means a free tile, even in a connected
    // patch. Only old files used the entire patch to determine its marks.
    private var fixedA1: Bool? = true
    var squareTriangle: [Tile]?
    var boyleC4: [Tile]?
    var boyleF4: [Tile]?
    var strict = true
    var marks = true

    // Keep the original five boards' shared setting and JSON key.
    private var standardBars = false
    private enum CodingKeys: String, CodingKey {
        case octagonalConversion, dodecagonalConversion
        case version, migration, family, rhombs, kites, octagonal, socolar, squareTriangle
        case boyleC4, boyleF4, strict, marks, standardBars = "bars"
        case octagonalA1, socolarA1, c4Lines, f4Lines, fixedA1
    }

    private struct Lines: Codable, Equatable {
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
    func usesA1(_ family: Family) -> Bool {
        switch family {
        case .octagonal: return octagonalA1 ?? true
        case .socolar: return socolarA1 ?? true
        default: return false
        }
    }

    var refined: Bool {
        get { usesA1(family) }
        set {
            if family == .octagonal { octagonalA1 = newValue }
            if family == .socolar { socolarA1 = newValue }
        }
    }

    var needsProjection: Bool {
        (family == .octagonal || family == .socolar) && (marks || (bars && refined))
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
            if octagonalConversion?.includes(family) == true { octagonalConversion = nil }
            if dodecagonalConversion?.includes(family) == true { dodecagonalConversion = nil }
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
        try decode(data).validated()
    }

    static func decode(_ data: Data) throws -> Workspace {
        let header = try JSONDecoder().decode(Header.self, from: data)
        guard (1...currentVersion).contains(header.version) else { throw BoardError.unsupported(header.version) }
        return try JSONDecoder().decode(Workspace.self, from: data)
    }

    private struct Header: Decodable { let version: Int }

    static func checkDestination(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else {
            throw BoardError.unrecognized
        }
        if (1..<currentVersion).contains(header.version) { throw BoardError.original }
        guard header.version == currentVersion else { throw BoardError.unsupported(header.version) }
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(self)
        guard try Self.read(data) == self else { throw BoardError.readback }
        return data
    }

    // Format 3 has the identical fixed-tile and display fields. The export
    // is a separate file and never becomes this tab's save destination.
    func legacyCopy() throws -> Data {
        guard version == Self.currentVersion, fixedA1 == true else { throw BoardError.readback }
        if socolar?.contains(where: \.hasExplicitSocolarMarks) == true {
            throw BoardError.incompatible("This workspace contains Socolar keys that 0.9.5 cannot represent.")
        }
        if octagonalConversion != nil || dodecagonalConversion != nil {
            throw BoardError.incompatible("Version 0.9.5 cannot retain the conversion record and its boundary evidence.")
        }
        if migration?.needsRotationChoice == true {
            throw BoardError.incompatible("Version 0.9.5 cannot flag unverified markings from an earlier import.")
        }
        var copy = self
        copy.version = 3
        copy.migration = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(copy)
        var reopened = try Self.read(data)
        reopened.migration = migration
        guard reopened == self else { throw BoardError.readback }
        return data
    }

    func validated() throws -> Workspace {
        var doc = self
        guard (1...Self.currentVersion).contains(version) else { throw BoardError.unsupported(version) }
        guard doc.board(doc.family) != nil,
              version < Self.currentVersion || fixedA1 == true,
              version == Self.currentVersion || socolar?.contains(where: \.hasExplicitSocolarMarks) != true
        else { throw CocoaError(.fileReadCorruptFile) }
        for family in Family.allCases {
            guard let list = doc.board(family) else { continue }
            guard TileNeighborhood().check(list, family: family) != .blocked else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        if let record = migration {
            guard version == Self.currentVersion, (1..<version).contains(record.fromVersion),
                  (0...Int(Int32.max)).contains(record.octagonalRotations),
                  (0...Int(Int32.max)).contains(record.socolarRotations) else { throw CocoaError(.fileReadCorruptFile) }
        }
        for (order, item) in [(8, octagonalConversion), (12, dodecagonalConversion)] {
            guard let record = item else { continue }
            guard version == Self.currentVersion, record.source.order == order, record.valid(in: doc),
                  record.partial || record.omitted.isEmpty, Set(record.omitted).count == record.omitted.count
            else { throw CocoaError(.fileReadCorruptFile) }
        }
        if version < Self.currentVersion {
            // File order cannot supply missing keys. Opening these poses
            // with their saved turns requires an explicit choice at import.
            func missing(_ board: [Tile]?) -> Int {
                guard fixedA1 != true else { return 0 }
                return board?.filter { !$0.hasA1Registration }.count ?? 0
            }
            doc.migration = Migration(fromVersion: version, octagonalRotations: missing(octagonal),
                                      socolarRotations: missing(socolar))
            doc.version = Self.currentVersion
            doc.fixedA1 = true
        }
        return doc
    }
}

@MainActor final class Studio: ObservableObject {
    let clusterIndicator = ClusterIndicator()
    @Published private var tabs: [WorkspaceTab]
    @Published private var active: WorkspaceTab
    private let session: TabSession?

    var tabCount: Int { tabs.count }
    var activeTabID: UUID { active.item.id }
    var tabItems: [WorkspaceTabItem] { tabs.map { $0.item } }
    var lastBoard: URL? { active.item.url }
    private(set) var document: Workspace {
        get { active.document }
        set {
            objectWillChange.send()
            active.document = newValue
            session?.write(active)
        }
    }
    @Published private(set) var brush: Kind
    @Published private(set) var turn: Int
    @Published private(set) var brushMirrored = false
    var canFlip: Bool { selectedIndices.count <= 1 && canvas?.isPasting != true && (selected?.kind ?? brush).canMirror }
    var isFlipped: Bool { selected?.mirrored ?? brushMirrored }
    @Published var tool: Tool = .place
    private var groupPivot: Vertex?
    @Published var selectedIndices = IndexSet() {
        didSet { if selectedIndices != oldValue { groupPivot = nil } }
    }
    var selection: Int? {
        get { selectedIndices.count == 1 ? selectedIndices.first : nil }
        set { selectedIndices = newValue.map { IndexSet(integer: $0) } ?? [] }
    }
    @Published var hint = ""
    @Published var hintIsError = false
    @Published var zoom = 100
    @Published var helpVisible = false
    @Published var showsWelcome = true
    // Index only the newly decided edges. Pointer movement never has to
    // scan all forced moves or repeat the line analysis.
    private(set) var inferredFits = [PenroseCore.Edge: Tile]()
    private(set) var conflictIndex: Int?
    func nextConflict() {
        guard let sites = analysis?.conflictSites, !sites.isEmpty else { return }
        let index = ((conflictIndex ?? -1) + 1) % sites.count
        conflictIndex = index
        canvas?.reveal(sites[index], position: index + 1, total: sites.count)
    }

    // Show each precision issue once while it persists. Keep the explanation
    // accessible in the bar after dismissal, including during Auto Complete.
    @Published var showPrecisionWarning = false
    private var lastPrecisionWarning: String?

    @Published private(set) var analysis: BoundaryAnalysis? {
        didSet {
            if conflictIndex != nil && hint.hasPrefix("Conflict ") {
                hint = ""
                hintIsError = false
            }
            conflictIndex = nil
            inferredFits.removeAll()
            if let analysis, analysis.precisionWarning != lastPrecisionWarning {
                lastPrecisionWarning = analysis.precisionWarning
                showPrecisionWarning = lastPrecisionWarning != nil
            }
            // An unrelated blocked edge pauses the batch, but the individual
            // suggestions are still relevant when examining other edges.
            guard let analysis, !analysis.moves.isEmpty else { return }
            let decided = Set(family.hasA1Markings ? analysis.forcedEdges : analysis.lineForcedEdges)
            guard !decided.isEmpty else { return }
            for tile in analysis.moves {
                for side in tile.edges where decided.contains(side.reversed) {
                    inferredFits[side.reversed] = tile
                }
            }
        }
    }
    @Published private(set) var analysisEnabled = false
    @Published private(set) var inference: AmmannInference = .off
    @Published private(set) var isAutoCompleting = false
    @Published private(set) var completionPaused = false
    @Published var autoComplete = false {
        didSet {
            guard analysisEnabled, autoComplete != oldValue else { return }
            if autoComplete, inference == .off, AmmannInference.all.supports(family) {
                showAnalysis(true, extrapolating: .all)
            } else if !autoComplete {
                completionPaused = false
                if isAutoCompleting { showAnalysis(true, extrapolating: inference) }
            }
        }
    }

    private var analysisTask: Task<Void, Never>?

    func showAnalysis(_ enabled: Bool, extrapolating mode: AmmannInference = .off, completing: Bool = false) {
        analysisTask?.cancel()
        analysisTask = nil
        analysisEnabled = enabled
        if !enabled { autoComplete = false }
        isAutoCompleting = enabled && completing && autoComplete
        completionPaused = false
        let method = enabled && mode.supports(family) ? mode : .off
        if !enabled || method != inference {
            lastPrecisionWarning = nil
            showPrecisionWarning = false
        }
        inference = method
        analysis = nil
        guard enabled else { return }
        let input = tiles
        let revision = boardRevision
        let cascade = isAutoCompleting
        if input.count < 64 && !cascade {
            analysis = BoundaryAnalysis(input, extrapolating: method)
            return
        }
        // A move, undo, family change or closing the bar invalidates this pass.
        let worker = Task.detached(priority: .userInitiated) {
            var board = input
            var report = BoundaryAnalysis(input, extrapolating: method)
            var rounds = 0
            // A forced exterior can keep growing. Stop only between complete batches.
            while cascade && report.canPlace && !Task.isCancelled {
                if rounds >= 128 || board.count - input.count + report.moves.count > 10_000 { break }
                board.append(contentsOf: report.moves)
                rounds += 1
                report = BoundaryAnalysis(board, extrapolating: method)
            }
            return (board.dropFirst(input.count), report)
        }
        analysisTask = Task { [weak self] in
            let (additions, report) = await withTaskCancellationHandler {
                await worker.value
            } onCancel: { worker.cancel() }
            guard !Task.isCancelled, let self, self.boardRevision == revision else { return }
            // A completion can only append to the board it examined. The
            // initiating placement already recorded the undo state.
            if !additions.isEmpty {
                self.document.tiles.append(contentsOf: additions)
                self.preferences.lifetime.checkComposition(self.tiles)
                self.reloadCanvas(fit: false)
            }
            self.completionPaused = cascade && report.canPlace
            self.isAutoCompleting = false
            self.analysis = report
        }
    }

    func continueCompletion() {
        guard autoComplete, completionPaused, let analysis, analysis.canPlace else { return }
        place(analysis.moves)
    }

    func placeForced(all: Bool) {
        guard !isAutoCompleting, let a = analysis, a.canPlace else { return }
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
    @Published var inspection: [Tile]?

    func inspectSelection() {
        guard !selectedIndices.isEmpty, inspection == nil else { return }
        inspection = selectedIndices.map { tiles[$0] }
        preferences.lifetime.inspect(count: selectedIndices.count)
    }

    var canUndo: Bool { !active.undo.isEmpty }
    var canRedo: Bool { !active.redo.isEmpty }
    let preferences: Preferences
    private var changes: AnyCancellable?
    weak var canvas: TableView?
    private(set) var patch: Patch
    private let savesSession: Bool
    @Published var showingBoards = false
    @Published private(set) var recent: [URL] = []
    @Published private(set) var folder: URL?
    @Published var libraryRevision = 0
    @Published var expandedFolders = Set<URL>()
    private let recentKey = "Penrose.recent"
    private let folderKey = "Penrose.folder"

    var family: Family { document.family }
    var tiles: [Tile] { document.tiles }
    private var savedGrid: AmmannGrid?
    var displayedGrid: AmmannGrid? {
        document.bars && document.refined ? placedGrid : nil
    }
    var placedGrid: AmmannGrid? {
        guard document.needsProjection else { return nil }
        if savedGrid == nil { savedGrid = AmmannGrid(placed: tiles) }
        return savedGrid
    }
    var selected: Tile? {
        guard let i = selection, tiles.indices.contains(i) else { return nil }
        return tiles[i]
    }

    init(restore: Bool = true, tabDefaults: UserDefaults? = nil) {
        preferences = Preferences(restore: restore)
        savesSession = restore
        let defaults = UserDefaults.standard
        let store = (restore ? defaults : tabDefaults).map(TabSession.init)
        session = store
        let initial = store?.load() ?? {
            let tab = WorkspaceTab(Workspace())
            return (tabs: [tab], active: tab)
        }()
        tabs = initial.tabs
        active = initial.active
        let state = initial.active.document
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

    private func apply(_ state: Workspace, fit: Bool, completing: Bool = false) {
        let changedFamily = state.family != family
        document = state
        if changedFamily {
            brush = family.kinds[0]
            turn = brush.initialTurn
            brushMirrored = false
        }
        selection = nil
        reloadCanvas(fit: changedFamily || fit)
        if analysisEnabled {
            let mode: AmmannInference = changedFamily ? (autoComplete ? .all : .off) : inference
            showAnalysis(true, extrapolating: mode, completing: completing)
        }
    }

    private func reloadCanvas(fit: Bool) {
        if showsWelcome { showsWelcome = false }
        savedGrid = nil
        patch = Patch(tiles)
        boardRevision &+= 1
        canvas?.boardChanged(fit: fit)
    }

    private func commit(_ state: Workspace, fit: Bool = false, includeDisplay: Bool = false, completing: Bool = false) {
        active.undo.append(.init(state: document, fit: fit, includeDisplay: includeDisplay))
        if active.undo.count > 150 { active.undo.removeFirst() }
        active.redo.removeAll()
        apply(state, fit: fit, completing: completing)
        preferences.lifetime.checkComposition(state.tiles)
    }

    // Called only for a successful click with the brush. Paste, move, forced
    // batches and history restoration never enter the hand placement count.
    func placeByHand(_ tile: Tile, mismatch: Bool = false) {
        place([tile])
        preferences.lifetime.record(tile.kind, mismatch: mismatch && !document.strict)
    }

    func place(_ additions: [Tile]) {
        guard !additions.isEmpty else { return }
        var state = document
        state.tiles += additions
        commit(state, completing: autoComplete)
    }

    // A hole search runs off the main thread. Its result belongs to one board revision.
    func placeHoleFill(_ fill: [Tile], for revision: Int) {
        guard !isAutoCompleting, boardRevision == revision else { return }
        guard !fill.isEmpty, BoundaryAnalysis.compatible(fill, with: tiles) else {
            hint = "This fill has incompatible contacts. The board is unchanged."
            hintIsError = true
            return
        }
        edit(tiles + fill)
    }

    func edit(_ newTiles: [Tile], fit: Bool = false) {
        guard newTiles != tiles else { return }
        var state = document
        state.tiles = newTiles
        commit(state, fit: fit)
    }

    // Undoing a placement must not change the current rules or overlays.
    private func restore(_ change: WorkspaceTab.Change) {
        var state = change.state
        if !change.includeDisplay { state.copyDisplay(from: document) }
        apply(state, fit: change.fit)
    }

    func undo() {
        guard let last = active.undo.popLast() else { return }
        active.redo.append(.init(state: document, fit: last.fit, includeDisplay: last.includeDisplay))
        restore(last)
        preferences.lifetime.undo(at: boardRevision)
    }

    func redo() {
        guard let next = active.redo.popLast() else { return }
        active.undo.append(.init(state: document, fit: next.fit, includeDisplay: next.includeDisplay))
        preferences.lifetime.redo(from: boardRevision)
        restore(next)
    }

    func switchTo(_ family: Family) {
        guard self.family != family else { return }
        var state = document
        state.family = family
        if state.board(family) == nil {
            state.tiles = AmmannGrid.preservingFit(OtherTilings.example(family))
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
        edit(AmmannGrid.preservingFit(example?.tiles(family) ?? []), fit: true)
        canvas?.fit()
    }

    func use(_ newTool: Tool) {
        tool = newTool
        if newTool != .select { selection = nil }
        canvas?.resetInput()
    }

    func choose(_ kind: Kind) {
        guard family == kind.family else { return }
        if tool == .select || canvas?.isPasting == true { canvas?.resetInput() }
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
        canvas?.refreshBrush(preserve: true)
    }

    func set(_ flag: WritableKeyPath<Workspace, Bool>, _ value: Bool) {
        document[keyPath: flag] = value
        canvas?.refreshBrush(preserve: true)
    }

    func rotate(_ step: Int) {
        if let canvas, canvas.rotateActive(step) { return }
        let period = brush.orientationCount
        turn = (turn + step + period) % period
        tool = .place
        canvas?.refreshBrush()
    }

    /// Use a real vertex near the middle of the selection. Retain it while
    /// turning, even if symmetric polygons relabel their starting corners.
    func rotateGroup(_ step: Int) {
        let indices = selectedIndices
        guard indices.count > 1 else { return }
        let board = tiles
        let picked = indices.map { board[$0] }
        if groupPivot == nil {
            let middle = picked.reduce(CGPoint.zero) { $0 + $1.center } * (1 / CGFloat(picked.count))
            groupPivot = picked.lazy.flatMap(\.vertices).min { length($0.point - middle) < length($1.point - middle) }
        }
        guard let pivot = groupPivot else { return }
        let rotated = picked.map { $0.rotatedAround(pivot, by: step) }
        var rest = TileNeighborhood()
        for i in board.indices where !indices.contains(i) { rest.insert(board[i]) }
        let verdict = rest.check(rotated, family: family)
        guard verdict == .legal || (verdict == .mismatch && !document.strict) else {
            hint = verdict == .mismatch ? "Cannot rotate  ·  The markings would conflict" :
                "No room to rotate  ·  Drag the group clear first"
            hintIsError = true
            return
        }
        var result = board
        for (i, tile) in zip(indices, rotated) { result[i] = tile }
        edit(result)
        selectedIndices = indices
        groupPivot = pivot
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

    func removeSelection() {
        guard !selectedIndices.isEmpty else { return }
        var updated = tiles
        updated.remove(atOffsets: selectedIndices)
        edit(updated)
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

    func acceptTransform(_ output: [Tile], red: Bool = true, blue: Bool = true,
                         conversion: Workspace.Conversion? = nil) {
        guard let kind = output.first?.kind else { return }
        if conversion?.partial == true {
            let title = availableTitle(active.item.title + " (conversion)")
            insertTab(WorkspaceTab(document, title: title, dirty: true, protectedSource: active.item.protectedSource))
        }
        var state = document
        state.family = kind.family
        state.tiles = output
        if let conversion {
            if kind.family.order == 8 { state.octagonalConversion = conversion }
            else { state.dodecagonalConversion = conversion }
        }
        if kind.family.isBoyle {
            state.redBars = red
            state.blueBars = blue
        }
        tool = .place
        commit(state, fit: true, includeDisplay: kind.family.isBoyle)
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
        recent = [url] + recent.filter { $0 != url }.prefix(11)
        libraryRevision += 1
        if savesSession { UserDefaults.standard.set(recent.map(\.path), forKey: recentKey) }
    }

    func saveBoard(_ url: URL) throws {
        try saveBoard(url, tab: active)
    }

    private func saveBoard(_ url: URL, tab: WorkspaceTab) throws {
        let destination = url.resolvingSymlinksInPath()
        guard !tabs.contains(where: { $0 !== tab && $0.item.url == destination }) else {
            throw CocoaError(.fileWriteFileExists, userInfo: [
                NSLocalizedDescriptionKey: "This file is open in another tab. Choose a different name."
            ])
        }
        try Workspace.checkDestination(destination)
        guard !tabs.contains(where: { $0.item.protectedSource?.resolvingSymlinksInPath() == destination }) else {
            throw BoardError.original
        }
        try tab.document.encoded().write(to: destination, options: .atomic)
        tab.markSaved(at: destination)
        session?.write(tab)
        remember(destination)
    }

    func exportLegacyCopy() {
        do {
            let data = try document.legacyCopy()
            let panel = NSSavePanel()
            panel.title = "Export a copy for Penrose 0.9.5"
            panel.message = "Choose a new filename. This copy keeps all boards and markings. Import history stays in the current workspace."
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = active.item.title + " (0.9.5).json"
            panel.directoryURL = (active.item.url ?? active.item.protectedSource)?.deletingLastPathComponent() ?? folder
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to: url, options: .withoutOverwriting)
        } catch { NSAlert(error: error).runModal() }
    }

    func export(_ initialFormat: FigureExporter.Format = .pdf) {
        guard !tiles.isEmpty else { return }
        let panel = FigureExporter.savePanel(initialFormat)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let format = FigureExporter.format(for: url)
        do {
            let data = try FigureExporter.data(tiles, format: format, marks: document.marks,
                                               bars: document.bars, style: preferences.style, refined: document.refined,
                                               redBars: document.redBars, blueBars: document.blueBars)
            try data.write(to: url, options: .atomic)
        } catch { NSAlert(error: error).runModal() }
    }

    func save() { _ = save(active) }

    private func save(_ tab: WorkspaceTab) -> Bool {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = (tab.item.url ?? tab.item.protectedSource)?.deletingLastPathComponent() ?? folder
        var suggestedName = tab.item.title == "Untitled" ? "Penrose" : tab.item.title
        if suggestedName == tab.item.protectedSource?.deletingPathExtension().lastPathComponent {
            suggestedName += " (copy)"
        }
        panel.nameFieldStringValue = tab.item.url?.lastPathComponent ?? suggestedName + ".json"
        panel.title = "Save all boards in “\(tab.item.title)”"
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        do {
            try saveBoard(url, tab: tab)
            return true
        } catch {
            NSAlert(error: error).runModal()
            return false
        }
    }

    var hasEarlierSession: Bool { session?.hasPreviousSession == true }

    func importEarlierSession(onLaunch: Bool = false, present: @MainActor (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) {
        guard let session, canChangeTabs else { return }
        if onLaunch && session.takeRecoveryNotice() {
            let alert = NSAlert()
            alert.messageText = "Some tabs couldn’t be restored."
            alert.informativeText = "Penrose kept a recovery snapshot of the available session data. You can reopen saved files from the File menu."
            _ = present(alert)
        }
        guard session.hasPreviousSession,
              !onLaunch || session.shouldOfferImport else { return }
        do {
            let copies = try session.earlierCopies()
            let info = copies.tabs.map { $0.document.migration }
            let alert = MigrationPrompt.make(info, file: nil)
            if !copies.skipped.isEmpty {
                let positions = copies.skipped.map(String.init).joined(separator: ", ")
                alert.alertStyle = .warning
                alert.informativeText += "\n\nUnreadable tabs at positions \(positions) will be skipped. The earlier session will remain available in File."
            }
            let open = present(alert) == .alertFirstButtonReturn
            guard open && canChangeTabs else { session.rememberOffer(imported: false); return }
            for tab in copies.tabs { session.write(tab) }
            tabs.append(contentsOf: copies.tabs)
            activate(copies.tabs[copies.selected])
            session.rememberOffer(imported: copies.skipped.isEmpty)
        } catch {
            session.rememberOffer(imported: false)
            _ = present(NSAlert(error: error))
        }
    }

    func open() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = folder
        panel.title = "Open Penrose boards"
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls { openBoard(url) }
    }

    func readBoard(_ url: URL, present: @MainActor (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) throws {
        guard canChangeTabs, url.isFileURL else { return }
        let source = url.resolvingSymlinksInPath()
        if let tab = tabs.first(where: { $0.item.url == source }) {
            selectTab(tab.item.id)
        } else {
            let raw = try Workspace.decode(Data(contentsOf: source))
            let state = try raw.validated()
            if raw.version < Workspace.currentVersion {
                guard openMigratedCopy(state, source: source, present: present) else { return }
            } else {
                insertTab(WorkspaceTab(state, url: source))
            }
        }
        remember(source)
    }

    private func openMigratedCopy(_ state: Workspace, source: URL,
                                  present: @MainActor (NSAlert) -> NSApplication.ModalResponse) -> Bool {
        guard let info = state.migration else { return false }
        // Read the source again before reusing a tab. Either side can have
        // changed, and a saved branch may still protect the same original.
        if let copy = tabs.first(where: {
            $0.item.url == nil && $0.item.protectedSource == source && $0.document == state
        }) {
            selectTab(copy.item.id)
            return true
        }
        if info.needsRotationChoice {
            let tab = activeTabID
            guard present(MigrationPrompt.make([info], file: source.lastPathComponent)) == .alertFirstButtonReturn,
                  canChangeTabs, activeTabID == tab else { return false }
        }
        // An exact import is reproducible from disk until the first edit.
        // Adopting unrecorded rotations is itself an edit.
        let title = availableTitle(source.deletingPathExtension().lastPathComponent)
        insertTab(WorkspaceTab(state, title: title, dirty: info.needsRotationChoice, protectedSource: source))
        return true
    }

    func revertToSaved(present: @MainActor (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) {
        guard let url = lastBoard, canChangeTabs else { return }
        do {
            let raw = try Workspace.decode(Data(contentsOf: url))
            let state = try raw.validated()
            guard raw.version == Workspace.currentVersion else {
                _ = openMigratedCopy(state, source: url, present: present)
                return
            }
            if state != document { commit(state, fit: true, includeDisplay: true) }
            objectWillChange.send()
            active.markSaved(at: url)
            session?.write(active)
        } catch { NSAlert(error: error).runModal() }
    }

    func openBoard(_ url: URL) {
        guard url.isFileURL else { return }
        do { try readBoard(url) } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t open this Penrose file"
            alert.informativeText = (error as? BoardError)?.errorDescription
                ?? "Choose a Penrose JSON file with valid, non-overlapping tiles."
            alert.runModal()
        }
    }
}

extension Studio {
    // Sheets may be computing a result for the current workspace.
    var canChangeTabs: Bool {
        canvas?.window?.attachedSheet == nil && !holesVisible && !decapodVisible &&
        operation == nil && !helpVisible && inspection == nil
    }

    private func blankTab() -> WorkspaceTab {
        var state = Workspace()
        state.family = family
        state.tiles = []
        state.copyDisplay(from: document)
        return WorkspaceTab(state, title: availableTitle("Untitled"))
    }

    private func availableTitle(_ base: String) -> String {
        let names = Set(tabs.map { $0.item.title })
        var title = base
        var number = 1
        while names.contains(title) {
            number += 1
            title = "\(base) \(number)"
        }
        return title
    }

    func newTab() {
        guard canChangeTabs else { return }
        insertTab(blankTab())
    }

    func duplicateTab(_ id: UUID) {
        guard canChangeTabs, let index = tabs.firstIndex(where: { $0.item.id == id }) else { return }
        let source = tabs[index]
        let title = availableTitle(source.item.title + " copy")
        // Copy the in-memory boards, leaving the file association and undo history behind.
        let copy = WorkspaceTab(source.document, title: title, dirty: true, protectedSource: source.item.protectedSource)
        copy.editor = source === active ? currentEditor : source.editor
        insertTab(copy, at: index + 1)
    }

    private func insertTab(_ tab: WorkspaceTab, at index: Int? = nil) {
        tabs.insert(tab, at: index ?? tabs.endIndex)
        session?.write(tab)
        activate(tab)
    }

    func selectTab(_ id: UUID) {
        guard canChangeTabs, let tab = tabs.first(where: { $0.item.id == id }) else { return }
        activate(tab)
    }

    private var currentEditor: WorkspaceTab.Editor {
        .init(tool: tool, brush: brush, turn: turn, mirrored: brushMirrored,
              selection: selectedIndices, groupPivot: groupPivot, viewport: canvas?.viewport,
              analysis: analysisEnabled, inference: inference, autoComplete: autoComplete)
    }

    private func activate(_ tab: WorkspaceTab) {
        guard active !== tab else { return }
        active.editor = currentEditor
        if analysisEnabled { showAnalysis(false) }
        active = tab
        let editor = tab.editor
        brush = editor?.brush ?? family.kinds[0]
        turn = editor?.turn ?? brush.initialTurn
        brushMirrored = editor?.mirrored ?? false
        tool = editor?.tool ?? .place
        selectedIndices = editor?.selection ?? []
        groupPivot = editor?.groupPivot
        reloadCanvas(fit: editor?.viewport == nil)
        if let view = editor?.viewport { canvas?.viewport = view }
        if let editor, editor.analysis {
            autoComplete = editor.autoComplete
            showAnalysis(true, extrapolating: editor.inference)
        }
        session?.record(tabs, selected: activeTabID)
    }

    func cycleTab(_ direction: Int) {
        guard canChangeTabs, tabs.count > 1, let index = tabs.firstIndex(where: { $0 === active }) else { return }
        activate(tabs[(index + direction.signum() + tabs.count) % tabs.count])
    }

    func moveTab(_ id: UUID, to index: Int) {
        guard canChangeTabs, tabs.indices.contains(index),
              let from = tabs.firstIndex(where: { $0.item.id == id }), from != index else { return }
        var order = tabs
        let tab = order.remove(at: from)
        order.insert(tab, at: index)
        tabs = order
        session?.record(tabs, selected: activeTabID)
    }

    func closeTab(_ id: UUID) {
        guard canChangeTabs, let index = tabs.firstIndex(where: { $0.item.id == id }) else { return }
        let tab = tabs[index]
        if tab.needsSaveOnClose {
            let alert = NSAlert()
            alert.messageText = "Save changes to “\(tab.item.title)” before closing?"
            let location = tab.item.url.map { $0.path + "\n\n" } ?? ""
            alert.informativeText = tab.item.isDirty
                ? location + "Unsaved changes to the boards in this tab will be lost."
                : "The original file changed or is no longer available. Save a copy to keep the boards in this tab."
            alert.addButton(withTitle: "Save…")
            alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
            alert.addButton(withTitle: "Discard Changes").hasDestructiveAction = true
            switch alert.runModal() {
            case .alertFirstButtonReturn: guard save(tab) else { return }
            case .alertThirdButtonReturn: break
            default: return
            }
        }
        tabs.remove(at: index)
        if tabs.isEmpty {
            insertTab(blankTab())
        } else if active === tab {
            activate(tabs[min(index, tabs.count - 1)])
        } else {
            session?.record(tabs, selected: activeTabID)
        }
        session?.remove(id)
    }
}
