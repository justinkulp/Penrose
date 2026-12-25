import Foundation
import Combine
import PenroseCore

enum LifetimeAchievement: String, CaseIterable, Identifiable, Codable {
    case goldenRatioed, longDecember, thisIsFine, plotThickens, peerReview, meantToDoThat
    var id: String { rawValue }

    private var details: (title: String, goal: String, symbol: String) {
        switch self {
        case .goldenRatioed:
            ("Golden Ratioed", "Make a board with exactly 89 thick and 55 thin rhombs.", "diamond")
        case .longDecember:
            ("A Long December", "Turn on Cheer mode and build a decapod with L ≥ 1,225 hexagons per ray.", "snowflake")
        case .thisIsFine:
            ("This Is Fine", "Place a mismatched tile by hand in Defect mode.", "flame")
        case .plotThickens:
            ("The Plot Thickens", "Place 100 thick rhombs by hand in a row.", "square.stack.3d.up")
        case .peerReview:
            ("Peer Review", "Inspect a selection of at least 100 tiles.", "magnifyingglass")
        case .meantToDoThat:
            ("I Meant to Do That", "Undo a move, then redo it on the same board.", "arrow.uturn.forward")
        }
    }
    var title: String { details.title }
    var goal: String { details.goal }
    var symbol: String { details.symbol }
}

/// Local aggregates only. No board contents, event history or identifiers.
@MainActor final class LifetimeStatistics: ObservableObject {
    private static let key = "Penrose.lifetime.v1"
    private let defaults: UserDefaults?
    private var undoRevision: Int?

    private struct Record: Codable {
        var counts: [String: Int] = [:]
        var earned: Set<LifetimeAchievement> = []
        var thickRun = 0
        var enabled = true
    }

    @Published private var state: Record {
        didSet {
            guard let defaults, let data = try? JSONEncoder().encode(state) else { return }
            defaults.set(data, forKey: Self.key)
        }
    }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        var saved = defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Record.self, from: $0) } ?? Record()
        saved.counts = saved.counts.filter { Kind(rawValue: $0.key) != nil && $0.value > 0 && $0.value <= Self.maximum }
        saved.thickRun = min(max(saved.thickRun, 0), 100)
        state = saved
    }

    private static let maximum = Int.max / Kind.allCases.count
    var enabled: Bool {
        get { state.enabled }
        set { undoRevision = nil; state.enabled = newValue }
    }
    var earned: Set<LifetimeAchievement> { state.earned }
    var thickRun: Int { state.thickRun }
    var total: Int { state.counts.values.reduce(0, +) }
    var discovered: Int { state.counts.count }
    var favourites: [Kind] {
        guard let high = state.counts.values.max() else { return [] }
        return Kind.allCases.filter { count($0) == high }
    }

    func count(_ kind: Kind) -> Int { state.counts[kind.rawValue, default: 0] }
    func count(in family: Family) -> Int { family.kinds.reduce(0) { $0 + count($1) } }

    func record(_ kind: Kind, mismatch: Bool = false) {
        guard enabled, count(kind) < Self.maximum else { return }
        var next = state
        next.counts[kind.rawValue, default: 0] += 1
        next.thickRun = kind == .thick ? min(thickRun + 1, 100) : 0
        if next.thickRun == 100 { next.earned.insert(.plotThickens) }
        if mismatch { next.earned.insert(.thisIsFine) }
        state = next
    }

    private func award(_ goal: LifetimeAchievement) {
        guard enabled, !earned.contains(goal) else { return }
        state.earned.insert(goal)
    }

    func checkComposition(_ tiles: [Tile]) {
        guard enabled, !earned.contains(.goldenRatioed), tiles.count == 144,
              tiles.first?.kind.family == .rhombs else { return }
        if tiles.lazy.filter({ $0.kind == .thick }).count == 89 { award(.goldenRatioed) }
    }

    func inspect(count: Int) {
        if count >= 100 { award(.peerReview) }
    }

    func buildDecapod(length: Int, cheer: Bool) {
        if cheer && length >= 1225 { award(.longDecember) }
    }

    func undo(at revision: Int) { undoRevision = enabled ? revision : nil }
    func redo(from revision: Int) {
        if undoRevision == revision { award(.meantToDoThat) }
        undoRevision = nil
    }

    func reset() {
        undoRevision = nil
        state = Record(enabled: enabled)
    }
}

#if DEBUG
@MainActor func checkLifetimeStatistics() {
    let suite = "Penrose.LifetimeTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let stats = LifetimeStatistics(defaults: defaults)
    precondition(stats.total == 0 && stats.favourites.isEmpty && stats.enabled)
    stats.record(.octSquare)
    stats.record(.f4Square)
    precondition(stats.favourites == [.octSquare, .f4Square] && stats.discovered == 2)
    stats.record(.octSquare)
    stats.record(.octRhomb)
    stats.enabled = false
    stats.record(.thin)
    let reopened = LifetimeStatistics(defaults: defaults)
    precondition(reopened.total == 4 && !reopened.enabled && reopened.favourites == [.octSquare])
    precondition(reopened.count(in: .octagonal) == 3 && reopened.count(.f4Square) == 1)
    reopened.reset()
    let cleared = LifetimeStatistics(defaults: defaults)
    precondition(cleared.discovered == 0 && cleared.favourites.isEmpty && !cleared.enabled)
    cleared.inspect(count: 100)
    cleared.record(.thick, mismatch: true)
    precondition(cleared.earned.isEmpty)
    cleared.enabled = true
    cleared.record(.thick)
    cleared.record(.thin)
    for _ in 0..<99 { cleared.record(.thick) }
    cleared.inspect(count: 99)
    cleared.buildDecapod(length: 1224, cheer: true)
    cleared.buildDecapod(length: 1225, cheer: false)
    cleared.undo(at: 5)
    cleared.redo(from: 6)
    // Disjoint unit rhombs in two rows. One wrong species misses the goal.
    func row(_ n: Int, _ kind: Kind, _ y: Int) -> [Tile] {
        (0..<n).map { Tile(kind, at: Vertex(3 * $0, 0, y, 0)) }
    }
    cleared.checkComposition(row(90, .thick, 0) + row(54, .thin, 4))
    precondition(cleared.thickRun == 99 && cleared.earned.isEmpty)
    cleared.checkComposition(row(89, .thick, 0) + row(55, .thin, 4))
    cleared.inspect(count: 100)
    cleared.buildDecapod(length: 1225, cheer: true)
    cleared.undo(at: 7)
    cleared.redo(from: 7)
    let almost = LifetimeStatistics(defaults: defaults)
    almost.record(.thick)
    almost.record(.thin, mismatch: true)
    let complete = LifetimeStatistics(defaults: defaults)
    precondition(complete.thickRun == 0 && complete.earned == Set(LifetimeAchievement.allCases))
    complete.reset()
    precondition(LifetimeStatistics(defaults: defaults).earned.isEmpty)
    print("✓ Six visible achievements check thresholds, pause, persistence and reset")
    print("✓ Lifetime counts distinguish squares by tiling and preserve ties, pause and reset")
}
#endif
