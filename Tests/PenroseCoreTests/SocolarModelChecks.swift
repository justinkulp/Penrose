import Foundation
import PenroseCore

extension GeometryTests {
    func socolarModelChecks() throws {
        // Enumerate the 308 independent assignments from Fig. 5, using
        // absolute key rotations with the first directed edge horizontal.
        let shapes: [(Kind, [Int], [[Int]], Int)] = [
            (.dodecSquare, [-1,-1,1,1], [[0,2,4],[3,5,7],[0,2,4],[3,5,7]], 9),
            (.dodecSquare, [-1,-1,1,1], [[6,8,10],[3,5,7],[6,8,10],[3,5,7]], 9),
            (.dodecRhomb, [-1,1,-1,1], [[5,7,9],[0],[5,7,9],[8]], 13),
            (.dodecRhomb, [-1,1,-1,1], [[5,7,9],[2],[5,7,9],[6]], 13),
            (.hexagon, [-1,-1,-1,1,1,1], [[1,3],[0,10],[5,7],[2,4],[9,11],[6,8]], 34),
            (.hexagon, [-1,-1,-1,1,1,1], [[8,10],[3,5],[0,2],[7,9],[4,6],[1,11]], 34)
        ]
        var poses = Set<Tile>()
        for (kind, signs, domains, count) in shapes {
            let assignments = domains.reduce([[Int]()]) { partial, choices in
                partial.flatMap { p in choices.map { p + [$0] } }
            }
            for keys in assignments {
                guard let face = Tile.socolarFace(on: Tile(kind), signs: signs, keys: keys) else {
                    expect(false, test: "Missing Socolar face \(kind) \(keys)")
                    return
                }
                expect(poses.insert(face).inserted)
                let marks = AmmannGrid(placed: [face]).decorations[0].arrows
                expect(marks.map { -$0.edgeSign } == signs)
                expect(marks.compactMap(\.socolarKey) == keys)
                let copy = try JSONDecoder().decode(Tile.self, from: JSONEncoder().encode(face))
                expect(face == copy && face.socolarSectors == copy.socolarSectors)
                let image = try OtherTilings.inflate([face])
                expect(image.count == count)
                let patch = Patch(image)
                expect(patch.mismatchedEdges.isEmpty && patch.mismatchedVertices.isEmpty)
                let marksByTile = AmmannGrid(placed: image).decorations
                var claims = [Vertex: Int]()
                for (child, art) in zip(image, marksByTile) {
                    for (vertex, arrow) in zip(child.vertices, art.arrows) {
                        claims[vertex] = arrow.socolarKey
                    }
                }
                for (v, k) in zip(face.vertices, keys) {
                    let scaled = v + v + v.rotated(by: 1) + v.rotated(by: -1)
                    expect(claims[scaled] == k, test: "Preserve inherited Socolar vertex claims")
                }
            }
        }
        expect(poses.count == 308 && poses.filter(\.hasA1Registration).count == 26)
        expect(poses.filter(\.hasExplicitSocolarMarks).count == 282)
        // Two sector-compatible cases outside the old single-registration
        // alphabet. Rotate every mark and translate well away from zero.
        for (kind, keys) in [(Kind.dodecSquare, [6,5,10,3]), (.hexagon, [3,10,7,2,9,6])] {
            let signs = shapes.first { $0.0 == kind }!.1
            guard let face = Tile.socolarFace(on: Tile(kind), signs: signs, keys: keys) else {
                expect(false)
                return
            }
            expect(face.hasExplicitSocolarMarks)
            let image = try OtherTilings.inflate([face])
            expect(image.allSatisfy(\.hasA1Registration))
            for turn in 0..<12 {
                let shift = Vertex(1 << 36, -8, 17, 3, order: 12)
                let moved = Tile(kind, at: shift, turn: turn).carryingMarkings(of: face)
                let movedKeys = keys.map { ($0 + turn) % 12 }
                let art = AmmannGrid(placed: [moved]).decorations[0]
                expect(art.arrows.compactMap(\.socolarKey) == movedKeys)
                expect(Tile.socolarFace(on: moved.matchingPose,
                      signs: moved.matchingPose.vertices.map { signs[moved.vertices.firstIndex(of: $0)!] },
                      keys: moved.matchingPose.vertices.map { movedKeys[moved.vertices.firstIndex(of: $0)!] }) == moved)
                let offset = shift + shift + shift.rotated(by: 1) + shift.rotated(by: -1)
                let expected = image.map { t in
                    Tile(t.kind, at: t.origin.rotated(by: turn) + offset, turn: t.turn + turn)
                        .carryingMarkings(of: t)
                }
                expect(try OtherTilings.inflate([moved]) == expected)
            }
        }
        expect(Tile.socolarFace(on: Tile(.dodecSquare), signs: [-1,-1,1,1], keys: [6,5,10,4]) == nil)
        // Sectors [9,1) and [4,8) share the complete native word at
        // rotation zero, even though one demands F4 spoke class 2 and
        // the other demands class 0. A common key does not certify that
        // this intentionally incomplete star can be filled or inflated.
        let hexSigns = [-1,-1,-1,1,1,1]
        guard let left = Tile.socolarFace(on: Tile(.hexagon, turn: 9), signs: hexSigns,
                                        keys: [0,9,2,11,6,3]),
              let right = Tile.socolarFace(on: Tile(.hexagon, turn: 4), signs: hexSigns,
                                         keys: [0,7,4,11,8,5]),
              let conflict = Tile.socolarFace(on: Tile(.hexagon, turn: 4), signs: hexSigns,
                                            keys: [2,7,4,11,8,5]) else {
            expect(false, test: "Missing Socolar point-contact cases")
            return
        }
        let contacts = AmmannGrid(placed: [left, right]).decorations.map { $0.arrows[0] }
        expect(contacts[0].sharesVertexKey(with: contacts[1]))
        expect(contacts[0].vertexDirection != contacts[1].vertexDirection)
        expect(Set(left.vertices).intersection(right.vertices) == [left.origin])
        expect(Patch([left]).check(right) == .legal && Patch([right]).check(left) == .legal)
        expect(Patch([left]).check(conflict) == .mismatch && Patch([conflict]).check(left) == .mismatch)
        let defect = [left, conflict]
        let saved = try JSONDecoder().decode([Tile].self, from: JSONEncoder().encode(defect))
        expect(saved == defect && Patch(saved).mismatchedVertices == [left.origin])
        for pair in [[left, right], [right, left], defect] {
            expect((try? TilingTransform.inflationPreview(pair)) == nil)
        }
        let bad = Data("""
        {"kind":"dodecSquare","origin":[0,0,0,0,12],"turn":0,
         "socolar":{"glyph":"squareB","keys":[6,5,10,4]}}
        """.utf8)
        expect((try? JSONDecoder().decode(Tile.self, from: bad)) == nil)
    }
}
