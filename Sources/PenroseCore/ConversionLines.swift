import Foundation

/// Empirical check of the reconstructed artwork. Test whether the A1
/// bars bisect local red gaps of width 1/√2 in Boyle coordinates.
/// This tests a proposed phase alignment, not an MLD theorem. The blue
/// pattern is checked separately at seams and on the return trip.
struct ConversionLines {
    private var faces = [Tile: Tile]()
    private var triangles = [Vertex: Tile]()
    private var hubs = [Vertex: Tile]()

    init(boyle: [Tile]) {
        for tile in boyle {
            switch tile.kind {
            case .c4Octagon, .f4Dodecagon:
                hubs[tile.origin] = tile
            case .c4Square, .c4Rhomb:
                let kind: Kind = tile.kind == .c4Square ? .octSquare : .octRhomb
                faces[Tile(kind, at: tile.origin, turn: tile.turn).matchingPose] = tile
            case .f4Square, .f4Hexagon:
                faces[ShieldMap.parentFace(tile).matchingPose] = tile
            case .f4TriangleA, .f4TriangleB:
                triangles[ShieldMap.triangleCenter(tile)] = tile
            default: break
            }
        }
    }

    private static let scale = sqrt((2 + sqrt(CGFloat(3))) / 3)
    private static let tolerance: CGFloat = 1e-4 // C4 approximates the ideal cut radius.

    /// A Socolar hexagon can turn 120° without changing any vertex key.
    /// Prefer a square or shield with no red stroke inside an expected gap.
    /// Both face centers correspond under the +15° similarity. Use local
    /// coordinates so a large lattice translation cannot change this choice.
    static func preservesGaps(of source: Tile, on face: Tile) -> Bool {
        let zero = Vertex.zero(order: 12)
        let held = source.translated(by: zero - source.origin)
        let cut = face.translated(by: zero - face.origin)
        let p = held.center, q = cut.center
        let red = cut.boyleLines.filter(\.isRed)
        for bar in AmmannGrid(placed: [held]).decorations[0].segments {
            let normal = Vertex.unit(bar.normal, order: 12).point
            let offset = scale * (normal.x*(bar.a.x-p.x) + normal.y*(bar.a.y-p.y))
            let angle = CGFloat(2*bar.normal + 1) * .pi / 12
            let x = cos(angle), y = sin(angle)
            for line in red where abs(x*(line.b.x-line.a.x) + y*(line.b.y-line.a.y)) < tolerance {
                let d = x*(line.a.x-q.x) + y*(line.a.y-q.y)
                if abs(d-offset) < sqrt(0.125) - tolerance { return false }
            }
        }
        return true
    }

    /// The face must use the coordinates recovered by the inverse map.
    /// Only its own pieces can supply a bar, even across holes or islands.
    func matches(_ tile: Tile) -> Bool {
        let shield = tile.kind.family == .socolar
        guard shield || tile.kind.family == .octagonal else { return false }
        var pieces = [Tile]()
        if shield {
            for vertex in tile.vertices {
                guard let triangle = triangles[vertex] else { return false }
                pieces.append(triangle)
            }
        }
        if tile.kind != .dodecRhomb {
            guard let face = faces[tile.matchingPose] else { return false }
            pieces.append(face)
        }
        for corner in Set(pieces.flatMap(\.parentVertices)) {
            if let hub = hubs[corner] { pieces.append(hub) }
        }

        // Subtract lattice origins before projecting. In the shield map
        // the first triangle's centroid corresponds to the A1 tile's origin.
        let order = tile.kind.family.order
        let zero = Vertex.zero(order: order)
        let local = tile.translated(by: zero - tile.origin)
        let bars = AmmannGrid(placed: [local]).decorations[0].segments
        let shift = zero - (shield ? pieces[0].origin : tile.origin)
        let nearby = pieces.map { $0.translated(by: shift) }
        let red = nearby.flatMap(\.boyleLines).filter(\.isRed)
        let center = shield ? nearby[0].center : CGPoint.zero
        let scale: CGFloat = shield ? Self.scale : 1
        let turn: CGFloat = shield ? .pi / 12 : 0
        let tolerance = Self.tolerance
        let vertices = local.vertices.map(\.point)
        for j in 0..<(order / 2) {
            let angle = CGFloat(2*j) * .pi / CGFloat(order) + turn
            let x = cos(angle), y = sin(angle)
            let normal = Vertex.unit(j, order: order).point
            func a1Offset(_ p: CGPoint) -> CGFloat {
                scale * (normal.x*p.x + normal.y*p.y) + x*center.x + y*center.y
            }
            let extent = vertices.map(a1Offset)
            let lo = extent.min()!, hi = extent.max()!
            let offsets = red.compactMap { line -> CGFloat? in
                let a = x*line.a.x + y*line.a.y, b = x*line.b.x + y*line.b.y
                return abs(a-b) < tolerance ? (a+b)/2 : nil
            }.sorted()

            // Repeated fragments yield zero gaps. Only midlines crossing
            // the open A1 face count, even if a hub extends past its rim.
            var midlines = [CGFloat]()
            for (a, b) in zip(offsets, offsets.dropFirst()) where abs(b-a-sqrt(0.5)) < tolerance {
                let d = (a+b)/2
                if d > lo + tolerance && d < hi - tolerance { midlines.append(d) }
            }
            let actual = bars.filter { $0.normal == j }.map { a1Offset($0.a) }.sorted()
            guard actual.count == midlines.count,
                  zip(actual, midlines).allSatisfy({ abs($0-$1) < tolerance }) else { return false }
        }
        return !bars.isEmpty
    }

    /// Express the source keys on the recovered face in physical corner order.
    private func arrows(on tile: Tile) -> ConversionArrows? {
        var keys = [Int]()
        if tile.kind.family == .octagonal {
            guard let face = faces[tile.matchingPose] else { return nil }
            let tags = face.boyleArrows.filter { abs($0.tag) == 2 }
            let corners = face.parentVertices
            var signs = [Int]()
            for vertex in tile.vertices {
                guard let hub = hubs[vertex], let i = corners.firstIndex(of: vertex) else { return nil }
                keys.append(2 * ((hub.turn + 2) % 8))
                signs.append(tags[i].tag / 2)
            }
            return ConversionArrows(keys: keys, signs: signs)
        }
        var rotations = [Int]()
        for vertex in tile.vertices {
            guard let triangle = triangles[vertex],
                  let key = ConversionArrows.triangleKey(triangle.boyleArrows, turn: triangle.turn)
            else { return nil }
            keys.append(key.sink)
            rotations.append(key.rotation)
        }
        return ConversionArrows(keys: keys, signs: nil, socolarKeys: rotations)
    }

    /// Prefer a native rotated motif when it accounts for all evidence.
    /// A generated patch can also contain registrations that a freely
    /// rotated tile cannot represent. Recover those from this face alone.
    func recover(_ faces: [Tile]) throws -> (tiles: [Tile], uncertain: Int) {
        var uncertain = 0
        let tiles = try faces.map { footprint -> Tile in
            try Task.checkCancellation()
            // The second triangle encountered can describe the same rhomb
            // from either tip. Normalize only this unmarked output polygon,
            // then reconstruct its actual orientation from the source.
            let face = footprint.matchingPose
            let corners = face.vertices, order = face.kind.family.order
            let period = face.kind.matchingOrientationCount
            let poses = stride(from: 0, to: order, by: period).map { turn in
                Tile(face.kind, at: corners[turn * corners.count / order], turn: face.turn + turn)
            }
            for candidate in poses where arrows(on: candidate)?.agrees(with: candidate) == true {
                if matches(candidate) { return candidate }
            }
            // A cropped patch can use a different local motif from the
            // brush. Enumerate the finite marked alphabet with the same
            // polygon. Only a unique match of keys and bars is verified.
            let catalog = face.kind.family == .octagonal
                ? OctagonalSubstitution.motifs : SocolarSubstitution.motifs
            var registered = [Tile]()
            for pose in poses {
                guard let evidence = arrows(on: pose) else { continue }
                for motif in catalog where motif.kind == face.kind {
                    let candidate = pose.carryingMarkings(of: motif)
                    if evidence.agrees(with: candidate) && matches(candidate) {
                        registered.append(candidate)
                    }
                }
            }
            if registered.count == 1 { return registered[0] }
            uncertain += 1
            let lineMatches = poses.filter(matches)
            return lineMatches.count == 1 ? lineMatches[0] : face
        }
        return (tiles, uncertain)
    }
}
