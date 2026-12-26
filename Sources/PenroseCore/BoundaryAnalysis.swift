import Foundation

/// An existing contradiction, a disagreement between forced candidates,
/// or an exposed edge for which line constraints rule out every local fit.
public enum LineConflictSite: Sendable {
    case crossing(Tile, Tile, CGPoint, CGPoint, proposed: Bool)
    case blocked(Edge)
}

/// One pass over a patch's exposed edges, including boundaries of holes.
/// "Forced" means one local fit remains after any requested line tests.
public struct BoundaryAnalysis: Sendable {
    /// Revalidate each marked tile against the occupied patch and all earlier
    /// additions. A single bad contact invalidates the entire proposed batch.
    public static func compatible(_ additions: [Tile], with tiles: [Tile]) -> Bool {
        let family = (tiles.first ?? additions.first)?.kind.family
        var previous = Neighborhoods(tiles)
        for tile in additions {
            guard !Task.isCancelled, tile.kind.family == family,
                  previous.patch(near: tile.center).check(tile) == .legal else { return false }
            previous.insert(tile)
        }
        return true
    }

    public let forcedEdges: [Edge]
    public let blockedEdges: [Edge]
    /// Distinct forced tiles, in order of first encounter on Patch.boundary.
    public let moves: [Tile]
    /// Two different forced tiles cannot coexist, even though each fits alone.
    public let forcedConflict: Bool

    /// Subsets whose status changes only after projecting lines.
    public let lineForcedEdges: [Edge]
    public let lineBlockedEdges: [Edge]
    /// Forced at no edge by local rules alone.
    public let lineMoves: [Tile]
    /// Inconsistent board, impossible continuation or incompatible forced lines.
    public let lineConflict: Bool
    public let conflictSites: [LineConflictSite]
    /// Only exterior analysis isolates conflicts and returns a filtered batch.
    public let exterior: ExteriorReport?
    /// No forcing or conflict verdict when line offsets cannot be resolved.
    public let precisionWarning: String?
    public var canPlace: Bool {
        precisionWarning == nil && !moves.isEmpty && (exterior != nil || (!lineConflict && !forcedConflict))
    }

    private init(withholding warning: String?, exterior: ExteriorReport? = nil) {
        precisionWarning = warning
        self.exterior = exterior
        forcedEdges = []
        blockedEdges = []
        moves = []
        lineForcedEdges = []
        lineBlockedEdges = []
        lineMoves = []
        lineConflict = false
        conflictSites = []
        forcedConflict = false
    }

    public init(_ tiles: [Tile], extrapolating mode: AmmannInference = .off) {
        let patch = Patch(tiles)
        var report = mode == .exterior && tiles.first?.kind.family == .rhombs
            ? ExteriorReport(patch: patch) : nil
        if let warning = mode.precisionWarning(for: tiles) {
            self = Self(withholding: warning, exterior: report)
            return
        }
        let kinds = Kind.allCases.filter { $0.family == tiles.first?.kind.family }
        let index = tiles.count > 64 ? Neighborhoods(tiles) : nil
        let cores = report?.cores ?? []
        let lines = AmmannIndex(tiles, mode: mode, cores: cores)
        let inconsistent = lines?.conflict == true
        if report != nil, inconsistent, let lines {
            // A tile fails against the board iff it contributes a mark or
            // an exclusion to at least one contradiction. Show both sides.
            for tile in tiles {
                if Task.isCancelled { break }
                if !lines.accepts(tile) { report?.collisions.insert(tile) }
            }
        }
        var byLine = [Edge]()
        var rejected = [Edge]()
        var localMoves = Set<Tile>()
        var forced = [Edge]()
        var blocked = [Edge]()
        var unique = [Tile]()
        var seen = Set<Tile>()

        for edge in patch.boundary {
            if Task.isCancelled || (inconsistent && report == nil) { break }
            if report?.rim.contains(edge) == true { continue }
            let nearby = index?.patch(near: edge.a.point) ?? patch
            let local = kinds.flatMap { nearby.placements(on: edge, kind: $0, strict: true) }
            let choices: [Tile]
            if let lines {
                choices = local.filter(lines.accepts)
                if local.count == 1 { localMoves.insert(local[0]) }
                if choices.isEmpty && !local.isEmpty {
                    rejected.append(edge)
                    report?.collisionEdges.insert(edge)
                    report?.collisions.formUnion(local)
                }
                if choices.count == 1 && local.count > 1 { byLine.append(edge) }
            } else {
                choices = local
            }
            if choices.isEmpty {
                blocked.append(edge)
            } else if choices.count == 1 {
                forced.append(edge)
                if seen.insert(choices[0]).inserted { unique.append(choices[0]) }
            }
        }
        guard unique.allSatisfy({ $0.origin.coefficients.allSatisfy { $0.magnitude <= 1 << 48 } }) else {
            self = Self(withholding: "A forced tile would exceed the coordinate range of a saved board. The round was withheld.", exterior: report)
            return
        }
        // A tile may pass every existing constraint, yet conflict with
        // another proposed tile. Withhold BOTH endpoints of every conflict.
        // The result must not depend on boundary enumeration order.
        let batch = lines != nil && unique.count > 1
            ? AmmannIndex(unique, mode: mode, cores: cores) : nil
        let lineClash = batch?.conflict == true
        let incompatible: Bool
        if report != nil {
            var withheld = Set<Tile>()
            var previous = Neighborhoods([])
            var overlap = false
            for tile in unique {
                if Task.isCancelled { break }
                if lineClash && batch?.accepts(tile) == false { withheld.insert(tile) }
                // P3 has pairwise overlap, contact and arrow tests. Record
                // every offending pair, including a third tile in a chain.
                let neighbors = previous.neighbors(near: tile.center)
                for other in neighbors where Patch([other]).check(tile) != .legal {
                    overlap = true
                    withheld.insert(other)
                    withheld.insert(tile)
                }
                previous.insert(tile)
            }
            if !withheld.isEmpty {
                report?.collisions.formUnion(withheld)
                let sides = Set(withheld.flatMap { $0.edges.map(\.reversed) })
                let affected = forced.filter { sides.contains($0) }
                report?.collisionEdges.formUnion(affected)
                blocked += affected
                unique.removeAll { withheld.contains($0) }
                forced.removeAll { sides.contains($0) }
                byLine.removeAll { sides.contains($0) }
            }
            incompatible = overlap
        } else {
            // Several moves together can invalidate a star or disagree
            // on a new shared key, edge arrow or bar crossing.
            incompatible = !Self.compatible(unique, with: tiles.first?.kind.family.isPenrose == false ? tiles : [])
        }
        if Task.isCancelled {
            self = Self(withholding: nil)
            return
        }

        var sites = [LineConflictSite]()
        if report == nil {
            if inconsistent, let lines { sites += lines.witnesses(in: tiles, proposed: false) }
            if lineClash, let batch { sites += batch.witnesses(in: unique, proposed: true) }
            sites += rejected.map(LineConflictSite.blocked)
        }
        precisionWarning = nil
        conflictSites = sites
        forcedConflict = incompatible
        lineConflict = inconsistent || !rejected.isEmpty || lineClash
        exterior = report
        lineForcedEdges = byLine
        lineBlockedEdges = rejected
        lineMoves = lines == nil ? [] : unique.filter { !localMoves.contains($0) }
        forcedEdges = forced
        blockedEdges = blocked
        moves = unique
    }
}

/// Every tile fits inside a unit disk about its vertex mean. A candidate
/// touching an edge endpoint is within one unit of that endpoint by center,
/// and a colliding neighbor within two more. A fourth unit allows for
/// projection roundoff. Patch performs the actual tests on exact vertices.
private struct Neighborhoods {
    private var cells = [SIMD2<Int>: [(Tile, CGPoint)]]()

    init(_ tiles: [Tile]) {
        for tile in tiles { insert(tile) }
    }

    private func cell(_ p: CGPoint) -> SIMD2<Int> {
        SIMD2(Int(floor(p.x / 4)), Int(floor(p.y / 4)))
    }

    mutating func insert(_ tile: Tile) {
        let p = tile.center
        cells[cell(p), default: []].append((tile, p))
    }

    func patch(near p: CGPoint) -> Patch { Patch(neighbors(near: p)) }

    func neighbors(near p: CGPoint) -> [Tile] {
        let key = cell(p)
        var nearby = [Tile]()
        for x in -1...1 {
            for y in -1...1 {
                guard let items = cells[key &+ SIMD2(x, y)] else { continue }
                for (tile, q) in items {
                    let dx = p.x - q.x, dy = p.y - q.y
                    if dx * dx + dy * dy <= 16 { nearby.append(tile) }
                }
            }
        }
        return nearby
    }
}
