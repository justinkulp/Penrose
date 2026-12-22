import Foundation
import PenroseCore

extension Family {
    var kinds: [Kind] { self == .rhombs ? [.thick, .thin] : [.kite, .dart] }
    var title: String { self == .rhombs ? "Rhombs" : "Kites & darts" }
}

extension Kind {
    var title: String { rawValue.capitalized }
    var initialTurn: Int { self == .thin ? 0 : 1 }
}

enum Example: String, CaseIterable {
    case rosette = "Rosette", star = "Star", sun = "Sun", decagon = "Decagon"

    static func choices(_ family: Family) -> [Example] {
        family == .rhombs ? [.rosette, .star, .decagon] : [.sun, .star]
    }

    func tiles(_ family: Family) -> [Tile] {
        let rotations = [1, 3, 5, 7, 9]
        if family == .kites {
            return rotations.map { Tile(self == .sun ? .kite : .dart, turn: $0) }
        }

        // Each row is a representative of a fivefold orbit, expressed in
        // the pentagrid basis 1, ζ², ζ⁴, ζ⁶, ζ⁸ and an initial tile turn.
        let seeds: [(Kind, [Int], Int)] = [
            (.thick, [ 0,  0,  0, 0, 0], 0),
            (.thin,  [ 1,  1,  1, 0, 0], 5),
            (.thick, [ 0,  1,  1, 1, 0], 5),
            (.thick, [ 1,  0,  0, 1, 1], 5),
            (.thick, [ 0,  0,  1, 1, 1], 5),
            (.thin,  [-1, -1,  0, 1, 1], 0),
            (.thin,  [ 0, -1, -1, 1, 1], 0)
        ]
        let count = self == .star ? 1 : self == .decagon ? 2 : seeds.count
        return seeds.prefix(count).flatMap { kind, coordinates, turn in
            rotations.map { rotation in
                var origin = Vertex.zero
                for (i, coefficient) in coordinates.enumerated() where coefficient != 0 {
                    let axis = Vertex.unit(2 * i + rotation)
                    origin = coefficient > 0 ? origin + axis : origin - axis
                }
                return Tile(kind, at: origin, turn: turn + rotation)
            }
        }
    }
}
