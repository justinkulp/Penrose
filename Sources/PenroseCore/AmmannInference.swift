import Foundation

/// Optional extrapolation across gaps. Ammann–Beenker and Socolar
/// use only local, fixed markings for forced moves.
public enum AmmannInference: String, CaseIterable, Sendable {
    case off, all, red, blue, exterior

    public func supports(_ family: Family) -> Bool {
        switch self {
        case .off: return false
        case .exterior: return family == .rhombs
        case .all: return family.isPenrose || family.isBoyle
        case .red, .blue: return family.isBoyle
        }
    }

    func precisionWarning(for tiles: [Tile]) -> String? {
        guard let family = tiles.first?.kind.family, supports(family) else { return nil }
        // Use a fixed reference even if the board is reordered. Differences
        // in the lattice followed by the compensated embedding below preserve
        // common translations and nearly cancelling free-drop coefficients.
        let anchor = tiles.lazy.map(\.origin).min {
            $0.coefficients.lexicographicallyPrecedes($1.coefficients)
        }!
        for tile in tiles {
            if Task.isCancelled || tile.kind.family != family { return nil }
            let p = (tile.origin - anchor).gridPoint
            // Twice the largest L1 radius bounds every projected separation,
            // including along a tangent. Allow for adjacent candidates and
            // core corners, then reserve 64 ulps for projection, cutting
            // and comparison. Never widen the marking tolerance.
            let span = 2 * (abs(p.x) + abs(p.y)) + 16
            if 64 * span.ulp >= Projection.tolerance(for: family) {
                return "The tiles are too far apart to compare Ammann lines reliably. "
                    + "Forced moves have been withheld. Choose Local only to use matching rules without extending lines."
            }
        }
        return nil
    }
}

/// By default assume a common grid, including across gaps. Exterior
/// analysis splits lines wherever they enter a protected decagon. In each
/// direction a straight line is specified by a single offset n·p. Any
/// offset strictly between a tile's extreme projections crosses its interior,
/// even for a connected concave tile. Such a crossing needs a matching bar.
/// Passing this necessary condition does not certify extendibility.
struct AmmannIndex {
    // Subtract on the exact lattice first. A common distant translation
    // can have huge, nearly cancelling cyclotomic coefficients.
    private let anchor: Vertex
    private let selected: [Int]
    private let axes: [Axis]
    private let cuts: [[Cut]]

    init?(_ tiles: [Tile], mode: AmmannInference, cores: [Hole] = []) {
        guard let first = tiles.first, mode.supports(first.kind.family) else { return nil }
        let family = first.kind.family
        anchor = first.origin
        let count = family.isPenrose ? 5 : family.order
        // The two Boyle grids occupy disjoint, interleaved directions,
        // with the parity of the red normals reversed between C4 and F4.
        selected = (0..<count).filter { i in
            let red = i.isMultiple(of: 2) == (family == .boyleC4)
            return mode == .all || mode == .exterior || (mode == .red) == red
        }
        // Separate tracks for the components of each punctured line.
        // Reuse the same physical holes when indexing a proposed batch.
        let normals = Self.poses[first.kind]![0]
        let cuts = normals.map { projection in
            cores.map { Cut($0, relativeTo: first.origin, normal: projection.normal) }
        }
        self.cuts = cuts
        var index = Array(repeating: Axis(), count: count * (cores.count + 1))
        for tile in tiles {
            if Task.isCancelled || tile.kind.family != family { return nil }
            let pose = Self.poses[tile.kind]![tile.poseIndex]
            let origin = (tile.origin - anchor).gridPoint
            for i in selected {
                pose[i].visit(origin, cuts: cuts[i]) { track, part, shift in
                    index[i + track * count].insert(part, shift: shift)
                    return true
                }
            }
        }
        for i in index.indices {
            if Task.isCancelled { return nil }
            index[i].finish()
        }
        axes = index
    }

    var conflict: Bool { axes.contains { $0.conflict } }

    func accepts(_ tile: Tile) -> Bool {
        let pose = Self.poses[tile.kind]![tile.poseIndex]
        let origin = (tile.origin - anchor).gridPoint
        return selected.allSatisfy { i in
            pose[i].visit(origin, cuts: cuts[i]) { track, part, shift in
                axes[i + track * cuts.count].accepts(part, shift: shift)
            }
        }
    }

    // Locate a witness for each excluded interval hit by an existing bar.
    // The same projections, tolerances and cut tracks drive the yes/no test.
    func witnesses(in tiles: [Tile], proposed: Bool) -> [LineConflictSite] {
        let bad = axes.map(\.conflict)
        guard bad.contains(true) else { return [] }
        var sources = Array(repeating: [CGFloat: Tile](), count: axes.count)
        var result = [LineConflictSite]()
        for collect in [true, false] {
            for tile in tiles {
                if Task.isCancelled { return [] }
                let pose = Self.poses[tile.kind]![tile.poseIndex]
                let origin = (tile.origin - anchor).gridPoint
                for i in selected {
                    pose[i].visit(origin, cuts: cuts[i]) { track, part, shift in
                        let index = i + track * cuts.count
                        guard bad[index] else { return true }
                        if collect {
                            for mark in part.marks { sources[index][mark + shift] = tile }
                            return true
                        }
                        for gap in part.gaps {
                            guard let mark = axes[index].firstMark(in: gap, shift: shift),
                                  let source = sources[index][mark] else { continue }
                            let n = part.normal
                            let base = anchor.point
                            func project(_ tile: Tile) -> CGPoint {
                                let center = tile.center
                                let d = mark - part.offset(CGPoint(x: center.x - base.x, y: center.y - base.y))
                                return CGPoint(x: center.x + d * n.x, y: center.y + d * n.y)
                            }
                            // Extend through both tiles, even when the two centers
                            // project onto exactly the same point of this line.
                            let a = project(source), b = project(tile)
                            let sign: CGFloat = (b.y - a.y) * n.x >= (b.x - a.x) * n.y ? 1 : -1
                            let start = CGPoint(x: a.x + sign * n.y, y: a.y - sign * n.x)
                            let end = CGPoint(x: b.x - sign * n.y, y: b.y + sign * n.x)
                            result.append(.crossing(source, tile, start, end, proposed: proposed))
                        }
                        return true
                    }
                }
            }
        }
        return result
    }

    private static let poses: [Kind: [[Projection]]] = {
        var result = [Kind: [[Projection]]]()
        for kind in Kind.allCases where AmmannInference.all.supports(kind.family) {
            let count = kind.orientationCount
            result[kind] = (0..<(kind.canMirror ? 2*count : count)).map { index in
                Projection.pose(Tile(kind, turn: index % count, mirrored: index >= count))
            }
        }
        return result
    }()
}

private extension Vertex {
    /// Free drops can have coefficients billions of times larger than
    /// the final coordinates. Even with an anchor, distant islands may
    /// still have large relative coefficients. Evaluate u + v√n with
    /// one fused multiply-add, then correct √n by its Newton residual.
    var gridPoint: CGPoint {
        let w = coefficients
        let a = w[0], b = w[1], c = w[2], d = w[3]
        func radical(_ u: Int, _ v: Int, _ n: Double) -> Double {
            let s = n.squareRoot()
            let residual = n.addingProduct(-s, s) / (2 * s)
            return Double(u).addingProduct(Double(v), s).addingProduct(Double(v), residual)
        }
        switch order {
        case 8:
            return CGPoint(x: radical(2*a, b-d, 2) / 2, y: radical(2*c, b+d, 2) / 2)
        case 12:
            return CGPoint(x: radical(2*a+c, b, 3) / 2, y: radical(2*d+b, c, 3) / 2)
        default:
            let sin72 = sqrt(10 + 2 * sqrt(5.0)) / 4
            return CGPoint(x: radical(4*a+b-c+d, b+c-d, 5) / 4,
                           y: radical(2*(c+d)-b, b, 5) * sin72 / 2)
        }
    }
}

/// For a regular P3 decagon the two support vertices along every
/// Ammann normal are antipodal. The segment joining them splits every
/// transverse line that meets the open hole, but leaves tangents intact.
private struct Cut {
    let band: ClosedRange<CGFloat>
    let level: CGFloat

    init(_ hole: Hole, relativeTo anchor: Vertex, normal n: CGPoint) {
        let points = hole.edges.map { ($0.a - anchor).gridPoint }
        let offsets = points.map { n.x * $0.x + n.y * $0.y }
        let a = points[0], b = points[5]
        level = (n.x * (a.y + b.y) - n.y * (a.x + b.x)) / 2
        band = (offsets.min()! + 1e-7)...(offsets.max()! - 1e-7)
    }
}

/// A tile has two kinds of evidence for each normal. Its marks require
/// lines, and the open intervals between marks exclude other lines.
private struct Projection {
    let normal: CGPoint
    var marks = [CGFloat]()
    var gaps = [ClosedRange<CGFloat>]()
    private var left = CGPoint(x: 0, y: 0)
    private var right = CGPoint(x: 0, y: 0)

    init(normal: CGPoint) { self.normal = normal }

    func offset(_ p: CGPoint) -> CGFloat {
        normal.x * p.x + normal.y * p.y
    }

    /// At a fixed offset the component of a line is identified by the
    /// number of holes below it along the tangent. Split *both* marks
    /// and excluded intervals, so the forward and reverse tests agree.
    @discardableResult
    func visit(_ origin: CGPoint, cuts: [Cut],
               _ check: (Int, Projection, CGFloat) -> Bool) -> Bool {
        let shift = offset(origin)
        guard !cuts.isEmpty else { return check(0, self, shift) }
        let low = shift + left.x, high = shift + right.x
        let base = normal.x * origin.y - normal.y * origin.x
        var track = 0
        var events = [(x: CGFloat, change: Int)]()
        for cut in cuts {
            let a = max(low, cut.band.lowerBound), b = min(high, cut.band.upperBound)
            guard a < b else { continue }
            // The intersection of a rhomb with this open strip is convex
            // and cannot cross the hole's diameter. Sample its side on a
            // chord of the rhomb, even when its center is outside the strip.
            let t = ((a - low) + (b - low)) / (2 * (right.x - left.x))
            guard base + left.y + t * (right.y - left.y) > cut.level else { continue }
            if a == low { track += 1 } else { events.append((a - shift, 1)) }
            if b < high { events.append((b - shift, -1)) }
        }
        if events.isEmpty { return check(track, self, shift) }
        events.sort { $0.x < $1.x }
        events.append((.infinity, 0))
        var start = -CGFloat.infinity
        for (end, change) in events {
            if start < end {
                var part = Projection(normal: normal)
                part.marks = marks.filter { start <= $0 && $0 < end }
                part.gaps = gaps.compactMap { gap in
                    let lo = max(start, gap.lowerBound), hi = min(end.nextDown, gap.upperBound)
                    return lo <= hi ? lo...hi : nil
                }
                if !check(track, part, shift) { return false }
            }
            track += change
            start = end
        }
        return true
    }

    // The C4 cut radius approximates (√2−1)/2 to about 3×10⁻⁵.
    // Leave room at both ends for this and for grazing contacts.
    // This tolerance is for markings only, never lattice incidence.
    static func tolerance(for family: Family) -> CGFloat {
        family == .boyleC4 ? 1e-4 : 1e-7
    }

    static func pose(_ tile: Tile) -> [Projection] {
        let family = tile.kind.family
        let n = family.isPenrose ? 5 : family.order
        var projections = (0..<n).map { i in
            let angle = CGFloat(i) * .pi / CGFloat(n)
            return Projection(normal: CGPoint(x: cos(angle), y: sin(angle)))
        }
        if family.isPenrose {
            for line in PenroseBars.segments(tile.edges, family: family) {
                let x = projections[line.normal].offset(line.a)
                projections[line.normal].marks.append(x)
            }
        } else {
            for line in tile.boyleLines {
                let angle = atan2(line.b.y - line.a.y, line.b.x - line.a.x)
                let i = (Int((angle * CGFloat(n) / .pi).rounded()) + n + n/2) % n
                let x = (projections[i].offset(line.a) + projections[i].offset(line.b)) / 2
                projections[i].marks.append(x)
            }
        }
        let tolerance = Self.tolerance(for: family)
        let vertices = tile.vertices.map(\.point)
        for i in 0..<n {
            let extent = vertices.map(projections[i].offset)
            let n = projections[i].normal
            func coordinates(_ k: Int) -> CGPoint {
                CGPoint(x: extent[k], y: n.x * vertices[k].y - n.y * vertices[k].x)
            }
            projections[i].left = coordinates(extent.indices.min { extent[$0] < extent[$1] }!)
            projections[i].right = coordinates(extent.indices.max { extent[$0] < extent[$1] }!)
            var allowed = projections[i].marks
            if tile.kind == .kite && allowed.isEmpty {
                // A neighboring dart's transverse bar bridges the notch,
                // passing through a kite tip at φ−φ²/4 along the long
                // edge. Permit that crossing without inventing a new bar.
                let phi = (1 + CGFloat(5).squareRoot()) / 2
                let longEdge = tile.turn % 5 == i ? tile.turn : tile.turn + 2
                let direction = Vertex.unit(longEdge).point
                allowed.append(projections[i].offset(direction) * (phi - phi*phi/4))
            }
            var low = extent.min()! + tolerance
            for x in allowed.sorted() + [extent.max()!] {
                let high = x - tolerance
                if low < high { projections[i].gaps.append(low...high) }
                low = x + tolerance
            }
        }
        return projections
    }
}

/// Sort the marks and merge the excluded intervals once. A candidate
/// then needs only binary searches, independent of the distance to a bar.
private struct Axis {
    private var marks = [CGFloat]()
    private var gaps = [ClosedRange<CGFloat>]()

    mutating func insert(_ p: Projection, shift: CGFloat) {
        for x in p.marks { marks.append(x + shift) }
        for gap in p.gaps { gaps.append((gap.lowerBound + shift)...(gap.upperBound + shift)) }
    }

    mutating func finish() {
        marks.sort()
        gaps.sort { $0.lowerBound < $1.lowerBound }
        var merged = [ClosedRange<CGFloat>]()
        for gap in gaps {
            if let last = merged.last, gap.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound...max(last.upperBound, gap.upperBound)
            } else {
                merged.append(gap)
            }
        }
        gaps = merged
    }

    var conflict: Bool { gaps.contains { crosses($0, shift: 0) } }

    func accepts(_ p: Projection, shift: CGFloat) -> Bool {
        // Existing lines through the candidate, then new lines projected
        // back through the board. Both tests are needed next to a gap.
        for gap in p.gaps where crosses(gap, shift: shift) { return false }
        for x in p.marks {
            let position = x + shift
            let i = lowerBound(gaps) { $0.upperBound < position }
            if i < gaps.count && gaps[i].contains(position) { return false }
        }
        return true
    }

    private func crosses(_ gap: ClosedRange<CGFloat>, shift: CGFloat) -> Bool {
        firstMark(in: gap, shift: shift) != nil
    }

    func firstMark(in gap: ClosedRange<CGFloat>, shift: CGFloat) -> CGFloat? {
        let i = lowerBound(marks) { $0 < gap.lowerBound + shift }
        return i < marks.count && marks[i] <= gap.upperBound + shift ? marks[i] : nil
    }

    private func lowerBound<T>(_ values: [T], before: (T) -> Bool) -> Int {
        var lo = 0, hi = values.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if before(values[mid]) { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}
