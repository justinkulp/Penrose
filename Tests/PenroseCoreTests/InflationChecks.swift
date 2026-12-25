import Foundation
import PenroseCore

extension GeometryTests {
    func inflationChecks() throws {
        // Register ONCE, then permute. Re-fitting the source after the
        // permutation would no longer compare the same scientific input.
        for family in [Family.octagonal, .socolar] {
            let n = family.order
            let example = AmmannGrid.preservingFit(OtherTilings.example(family))
            let first = try TilingTransform.inflationPreview(example)
            expect(first.warning == nil, test: "Verify registered \(family) sample")
            let reversed = try TilingTransform.inflationPreview(Array(example.reversed()))
            expect(reversed.warning == nil && Set(first.tiles) == Set(reversed.tiles),
                   test: "Every \(family) child registration is independent of input order")
            let saved = try JSONDecoder().decode([Tile].self, from: JSONEncoder().encode(first.tiles))
            expect(saved == first.tiles)
            expect(AmmannGrid(placed: saved).decorations == AmmannGrid(placed: first.tiles).decorations)
            checkInflatedSeams(first.tiles)
            let perParent = try example.flatMap { try OtherTilings.inflate([$0]) }
            expect(Set(first.tiles) == Set(perParent), test: "Patch is exactly the union of local replacements")
            #if DEBUG
            expect(try OtherTilings.checkInflationProjection(example, children: first.tiles) == nil)
            #endif
            // A distant disconnected island rules out a common window.
            // It must have zero influence on the original replacement.
            let far = Vertex(50,0,0,0,order: n)
            let island = example[0].translated(by: far)
            let together = try OtherTilings.inflate(example + [island])
            let islandOnly = try OtherTilings.inflate([island])
            expect(Set(together) == Set(first.tiles + islandOnly))
            #if DEBUG
            expect(try OtherTilings.checkInflationProjection(example + [island], children: together) != nil)
            #endif
            let d = Vertex(1 << 36, 0, 0, 0, order: n)
            // Multiplication by 1+√2 or 2+√3 on the first basis vector.
            let c = (n == 8 ? 1 : 2) << 36
            let shift = Vertex(c, c, 0, -(1 << 36), order: n)
            let moved = try TilingTransform.inflationPreview(example.map { $0.translated(by: d) })
            expect(moved.warning == nil && Set(moved.tiles) == Set(first.tiles.map { $0.translated(by: shift) }),
                   test: "Common translation commutes with \(family) inflation at the scaled offset")
            if family == .octagonal {
                // The internal multiplier 1−√2 reverses the chosen limiting
                // direction at the origin. A fresh geometry fit loses it.
                expect(centralKey(example) == [0])
                expect(centralKey(first.tiles) == [8], test: "Reverse the singular central key")
                let second = try TilingTransform.inflationPreview(saved)
                expect(second.warning == nil && centralKey(second.tiles) == [0])
            }

            var pairs = 0
            let kinds = Kind.allCases.filter { $0.family == family }
            for kind in kinds {
                let a = Tile(kind), patch = Patch([a])
                for edge in a.edges {
                    for other in kinds {
                        for b in patch.starFootprints(on: edge, kind: other) {
                            let placed = AmmannGrid.preservingFit([a,b])
                            let x = try TilingTransform.inflationPreview(placed)
                            let y = try TilingTransform.inflationPreview(Array(placed.reversed()))
                            expect(Set(x.tiles) == Set(y.tiles) && x.warning == y.warning,
                                   test: "Inflate the same \(kind) and \(other) in reverse order")
                            expect(x.warning == nil, test: "Use a shared registration on \(kind) and \(other)")
                            #if DEBUG
                            expect(try OtherTilings.checkInflationProjection(placed, children: x.tiles) == nil)
                            #endif
                            checkInflatedSeams(x.tiles)
                            pairs += 1
                        }
                    }
                }
            }
            expect(pairs == (n == 8 ? 20 : 38))
        }

        // The old sink arrow and the A1 lines coincide. The full key
        // distinguishes these inputs already at the center.
        let p = try registeredCrop(0.00001), q = try registeredCrop(0.00005)
        expect(p.count == 12 && p.map(\.matchingPose) == q.map(\.matchingPose))
        let before = AmmannGrid(placed: p), after = AmmannGrid(placed: q)
        expect(before.segments == after.segments)
        for (a,b) in zip(before.decorations, after.decorations) {
            expect(a.arrows.map(\.vertexDirection) == b.arrows.map(\.vertexDirection))
            expect(a.arrows.map(\.edgeSign) == b.arrows.map(\.edgeSign))
        }
        let x = try TilingTransform.inflationPreview(p)
        let y = try TilingTransform.inflationPreview(q)
        expect(x.warning == nil && y.warning == nil)
        let a = Dictionary(uniqueKeysWithValues: zip(x.tiles.map(\.matchingPose), AmmannGrid(placed: x.tiles).segments))
        let b = Dictionary(uniqueKeysWithValues: zip(y.tiles.map(\.matchingPose), AmmannGrid(placed: y.tiles).segments))
        expect(x.tiles.count == 252 && a.keys == b.keys)
        for (face, bars) in a { compareBars(bars, b[face]!) }
        expect(Set(x.tiles).subtracting(y.tiles).count == 36)
        expect(centralKey(p, order: 12) == [7] && centralKey(q, order: 12) == [5])
        expect(centralKey(x.tiles, order: 12) == [7] && centralKey(y.tiles, order: 12) == [5])

        func rejectConflict(_ input: [Tile]) {
            for rows in [input, Array(input.reversed())] {
                do {
                    _ = try TilingTransform.inflationPreview(rows)
                    expect(false, test: "Refuse conflicting vertex keys")
                } catch {
                    expect(error.localizedDescription.contains("shared vertex key"))
                }
            }
        }
        rejectConflict([p[0]] + q.dropFirst())
        let tinyP = try registeredCrop(1e-10, dx: 1e-9)
        let tinyQ = try registeredCrop(5e-10, dx: 1e-9)
        rejectConflict([tinyP[0]] + tinyQ.dropFirst())

        // Two near-singular registrations give the same local markings
        // even where a floating-point projection cannot certify them.
        let mu = 2 - sqrt(3.0)
        let mid = 1e-6 * mu + (mu - 0.31) * 1e-11 / mu
        let left = try registeredCrop(mid - 3.5e-14, dx: 1e-6)
        let right = try registeredCrop(mid + 3.5e-14, dx: 1e-6)
        let straddling = left.indices.map { $0.isMultiple(of: 2) ? left[$0] : right[$0] }
        let narrow = try TilingTransform.inflationPreview(straddling)
        expect(narrow.warning == nil && narrow.tiles == x.tiles)
        #if DEBUG
        expect(try OtherTilings.checkInflationProjection(straddling, children: narrow.tiles) != nil)
        #endif
        let pair = [Tile(.octRhomb), Tile(.octRhomb, turn: 1)]
        rejectConflict(pair)
        let marked = AmmannGrid.preservingFit(pair)
        expect(Set(marked.map(\.matchingPose)) == Set(pair))
        expect(AmmannGrid(placed: marked).decorations != AmmannGrid(placed: pair).decorations)
        expect(try TilingTransform.inflationPreview(marked).warning == nil)
    }

    /// Optional larger independent check. Intersect the output triangles
    /// with each scaled source triangle. Extra area outside the rim is fine.
    func inflationCoverage() throws {
        var boards = 0, parts = 0
        func check(_ patch: [Tile], _ steps: Int) throws {
            let family = patch[0].kind.family
            let factor: Double
            switch family {
            case .rhombs, .kites: factor = (1 + sqrt(5.0)) / 2
            case .octagonal: factor = 1 + sqrt(2.0)
            case .socolar, .squareTriangle: factor = 2 + sqrt(3.0)
            case .boyleC4, .boyleF4: preconditionFailure("No inflation defined")
            }
            var result = patch
            if family == .socolar {
                // Fig. 1(c) leaves two cuts on each exposed square side
                // and on alternate exposed hexagon sides. Account for
                // exactly those triangles using virtual unit squares, never
                // emitted into the board. No allowance for interior gaps.
                func scaled(_ v: Vertex) -> Vertex {
                    v + v + v.rotated(by: 1) + v.rotated(by: -1)
                }
                for _ in 0..<steps {
                    let next = try OtherTilings.inflate(result)
                    let exposed = Set(Patch(result).boundary)
                    var cover = Set(next.map(\.matchingPose))
                    for tile in result where tile.kind != .dodecRhomb {
                        let arrows = AmmannGrid(placed: [tile]).decorations[0].arrows
                        for (edge, mark) in zip(tile.edges, arrows) where exposed.contains(edge) {
                            if tile.kind == .hexagon &&
                                !(edge.direction - mark.socolarKey!).isMultiple(of: 2) { continue }
                            cover.insert(Tile(.dodecSquare, at: scaled(edge.a), turn: edge.direction-2).matchingPose)
                            cover.insert(Tile(.dodecSquare, at: scaled(edge.b), turn: edge.direction+5).matchingPose)
                        }
                    }
                    parts += checkCoverage(result, by: Array(cover), scale: factor)
                    result = next
                }
                boards += 1
                return
            }
            for _ in 0..<steps { result = try TilingTransform.inflationPreview(result).tiles }
            parts += checkCoverage(patch, by: result, scale: pow(factor, Double(steps)))
            boards += 1
        }
        for kind in Kind.allCases where !kind.family.isBoyle {
            let v = Vertex(3, -1, 5, 2, order: kind.family.order)
            for turn in 0..<kind.orientationCount { try check([Tile(kind, at: v, turn: turn)], 2) }
        }
        for family in [Family.octagonal, .socolar] {
            let kinds = Kind.allCases.filter { $0.family == family }
            for kind in kinds {
                let a = Tile(kind), patch = Patch([a])
                for edge in patch.boundary {
                    for other in kinds {
                        for b in patch.starFootprints(on: edge, kind: other) {
                            let pair = AmmannGrid.preservingFit([a,b])
                            try check(pair, 1)
                            try check(Array(pair.reversed()), 1)
                        }
                    }
                }
            }
        }
        for family in Family.allCases where !family.isBoyle {
            if family.isPenrose {
                try check((0..<5).map { Tile(family == .rhombs ? .thick : .dart, turn: 2*$0) }, 6)
            } else {
                try check(AmmannGrid.preservingFit(OtherTilings.example(family)), family == .octagonal ? 2 : 1)
            }
        }
        print("Checked inflation coverage on \(boards) patches, \(parts) scaled source triangles.")
    }

    private func registeredCrop(_ dy: Double, dx: Double = 0.0001) throws -> [Tile] {
        // The internal embedding is ζ ↦ ζ⁵. Supply two distinct common
        // shifts through the same document decoder used for saved boards.
        struct Entry: Encodable {
            struct Phase: Encodable {
                let x, y: Double
                let m, n, turn, tieTurn: Int
            }
            let kind: Kind
            let origin: Vertex
            let turn: Int
            let a1: Phase
        }
        let raw = OtherTilings.example(.socolar).filter { hypot($0.center.x, $0.center.y) < 2 }
        let rows = raw.map { t -> Entry in
            let v = t.origin.coefficients
            var x = dx, y = dy
            for k in 0..<4 {
                let theta = 5 * Double(k) * Double.pi / 6
                x += cos(theta) * Double(v[k])
                y += sin(theta) * Double(v[k])
            }
            let m = (301 + v[0] - v[2]) % 3, n = (301 + v[1] - v[3]) % 3
            return Entry(kind: t.kind, origin: t.origin, turn: t.turn,
                         a1: .init(x: x, y: y, m: m, n: n, turn: t.turn, tieTurn: 0))
        }
        return try JSONDecoder().decode([Tile].self, from: JSONEncoder().encode(rows))
    }

    private func centralKey(_ tiles: [Tile], order: Int = 8) -> Set<Int> {
        var keys = Set<Int>()
        for tile in tiles {
            guard let i = tile.vertices.firstIndex(of: Vertex.zero(order: order)) else { continue }
            let mark = AmmannGrid(placed: [tile]).decorations[0].arrows[i]
            keys.insert(mark.socolarKey ?? mark.vertexDirection)
        }
        return keys
    }

    private func checkInflatedSeams(_ tiles: [Tile]) {
        var keys = [Vertex: Int](), signs = [Edge: Int]()
        let decorations = AmmannGrid(placed: tiles).decorations
        for (tile, marks) in zip(tiles, decorations) {
            expect(tile.edges.count == marks.arrows.count)
            for (edge, mark) in zip(tile.edges, marks.arrows) {
                let direction = mark.socolarKey ?? mark.vertexDirection
                if let key = keys[edge.a] { expect(key == direction) }
                if let sign = signs[edge.reversed] { expect(sign == -mark.edgeSign) }
                keys[edge.a] = direction
                signs[edge] = mark.edgeSign
            }
        }
        checkGrid(tiles, decorations.map(\.segments))
    }
}
