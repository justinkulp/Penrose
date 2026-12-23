/// Unit P3 decapods centered at zero. Read the signs counterclockwise
/// around the hole, starting with the horizontal bottom side in lattice
/// coordinates. + follows that traversal, - opposes it. The app's 18°
/// view rotation applies to the whole patch, including the hole.
public enum Decapod {
    /// Total number of three-rhomb cells on each of the ten outward rays.
    /// The original collar already contains two per ray.
    public static let wormLengths = 2...10_000

    /// Each extra step appends 30 ordinary editable rhombs. An invalid word
    /// or length returns an empty patch.
    public static func exterior(_ word: String, wormLength: Int = 2) -> [Tile] {
        guard wormLengths.contains(wormLength), word.utf8.count == 10,
              word.allSatisfy({ $0 == "+" || $0 == "-" }) else { return [] }
        var result: [Tile] = []
        result.reserveCapacity(30 * wormLength + 10)

        // The singular pentagrid through zero gives ten radial strips.
        // Take the first two triple crossings of each strip. Each is a
        // hexagon of three rhombs. Reflect both triples together to reverse
        // the rim arrow without changing either lateral seam. The thick
        // rhomb at the right endpoint is common to both resolutions.
        for (j, sign) in word.enumerated() {
            // A → B has direction ζ^j and unit length. L and R are the
            // two vertices one radial step beyond A and B.
            let a = Vertex.unit(j - 3).timesPhi
            let b = Vertex.unit(j - 2).timesPhi
            let l = a.timesPhi, r = b.timesPhi
            func put(_ kind: Kind, _ origin: Vertex, _ turn: Int) {
                result.append(Tile(kind, at: origin, turn: j + turn))
            }
            if sign == "+" {
                put(.thick, r, 3)
                put(.thin, l, 8)
                put(.thick, r, 5)
                let far = r + a
                put(.thin, far, 0)
                put(.thick, far, 4)
                put(.thin, far, 6)
            } else {
                put(.thick, l, 0)
                put(.thin, r, 3)
                put(.thick, l, 8)
                let far = l + b
                put(.thin, far, 1)
                put(.thick, far, 9)
                put(.thin, far, 5)
            }
            put(.thick, r, 7)
        }
        guard wormLength > 2 else { return result }
        // Triple crossings along a singular grid ray have spacings 1 and φ.
        // Their cells translate the rim edge outward by 2 sin(72°) or 2 sin(36°).
        let long = (0..<10).map { Vertex.unit($0 - 2) - Vertex.unit($0 + 2) }
        let short = (0..<10).map { Vertex.unit($0 - 1) - Vertex.unit($0 + 1) }
        var offset = zip(long, short).map { $0 + $1 }
        for isLong in longCells.prefix(wormLength).dropFirst(2) {
            for j in 0..<10 {
                // Reuse the collar template resolved by this rim sign.
                // The short template starts one long step beyond the rim.
                let start = 7 * j + (isLong ? 0 : 3)
                let delta = isLong ? offset[j] : offset[j] - long[j]
                for k in start..<(start + 3) {
                    let next = result[k].translated(by: delta)
                    result.append(next)
                }
                offset[j] = offset[j] + (isLong ? long[j] : short[j])
            }
        }
        return result
    }

    // Fibonacci order L → LS, S → L. The seed already contains the image of L.
    private static let longCells: [Bool] = {
        var letters = [true, false]
        var i = 1
        while letters.count < wormLengths.upperBound {
            letters.append(true)
            if letters[i] { letters.append(false) }
            i += 1
        }
        return letters
    }()

    /// For this particular unit, all-single-arrow decagon, the ten
    /// rotations of one marked cartwheel are the only possible fillings.
    /// Return its marked tiles in the same coordinates as the collar.
    public static func filling(_ word: String) -> [Tile]? {
        guard word.utf8.count == 10 else { return nil }
        let signs = Array(word.utf8), pattern = Array("++-++--+--".utf8)
        guard let j = (0..<10).first(where: { offset in
            pattern.indices.allSatisfy { signs[($0 + offset) % 10] == pattern[$0] }
        }) else { return nil }

        // Group the ten rhombs by the vertex where their double arrows meet.
        let a = Vertex.unit(j + 5), b = Vertex.unit(j + 2), c = Vertex.unit(j + 9)
        return [
            Tile(.thick, at: a, turn: j + 7), Tile(.thin, at: a, turn: j + 3),
            Tile(.thin, at: a, turn: j + 9),
            Tile(.thick, at: b, turn: j + 4), Tile(.thick, at: b, turn: j + 6),
            Tile(.thick, at: b, turn: j + 8), Tile(.thin, at: b, turn: j),
            Tile(.thick, at: c, turn: j + 5), Tile(.thin, at: c, turn: j + 1),
            Tile(.thin, at: c, turn: j + 7)
        ]
    }
}
