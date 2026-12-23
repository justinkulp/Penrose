import Foundation
import PenroseCore

extension Family {
    var kinds: [Kind] { Kind.allCases.filter { $0.family == self } }
    var title: String {
        switch self {
        case .rhombs: return "Penrose · Rhombs"
        case .kites: return "Penrose · Kites & darts"
        case .octagonal: return "8 · Ammann–Beenker"
        case .socolar: return "12 · Socolar"
        case .squareTriangle: return "12 · Square–triangle"
        case .boyleC4: return "8-fold · Boyle’s C4"
        case .boyleF4: return "12-fold · Boyle’s F4"
        }
    }
    var degrees: Int { 360 / order }
    var angle: CGFloat { isPenrose ? .pi / 10 : 0 }
    var scaleLabel: String { isPenrose ? "φ" : (order == 8 ? "1 + √2" : "2 + √3") }
    var inflation: CGFloat { isPenrose ? (1 + sqrt(5.0))/2 : (order == 8 ? 1 + sqrt(2.0) : 2 + sqrt(3.0)) }
}

extension Kind {
    var title: String {
        switch self {
        case .octSquare, .dodecSquare, .triSquare, .c4Square, .f4Square: return "Square"
        case .octRhomb, .dodecRhomb, .c4Rhomb: return "Rhomb"
        case .c4Octagon: return "Octagon"
        case .f4Dodecagon: return "Vertex A"
        case .f4DodecagonB: return "Vertex B"
        case .f4TriangleA: return "Triangle A"
        case .f4TriangleB: return "Triangle B"
        case .f4Hexagon: return "Hexagon"
        default: return rawValue.capitalized
        }
    }
    var initialTurn: Int { self == .thin || !family.isPenrose ? 0 : 1 }
}

enum Example: String, CaseIterable {
    case rosette = "Rosette", star = "Star", sun = "Sun", decagon = "Decagon"

    case patch = "Sample patch", wheel = "Wheel"

    static func choices(_ family: Family) -> [Example] {
        if family.isBoyle { return [.patch] }
        if !family.isPenrose { return [.patch, .wheel] }
        return family == .rhombs ? [.rosette, .star, .decagon] : [.sun, .star]
    }

    func tiles(_ family: Family) -> [Tile] {
        if !family.isPenrose {
            guard self == .wheel, !family.isBoyle else { return OtherTilings.example(family) }
            switch family {
            case .octagonal: return (0..<8).map { Tile(.octRhomb, turn: $0) }
            case .socolar:
                return [0, 4, 8].flatMap { [Tile(.dodecRhomb, turn: $0), Tile(.dodecSquare, turn: $0 + 1)] }
            default: return stride(from: 0, to: 12, by: 2).map { Tile(.triangle, turn: $0) }
            }
        }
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
