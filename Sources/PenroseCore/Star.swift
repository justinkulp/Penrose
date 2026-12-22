/// Local rules for unmarked polygons. A valid corner must occur at the
/// specified angles in some complete star, including across empty sectors.
/// This tests a single vertex at a time and makes no extension claim.
struct Star: Sendable {
    private var rays = 0
    private var interior = 0

    mutating func add(_ edges: [Edge], _ index: Int) {
        let n = edges[index].a.order
        let start = edges[index].direction
        let end = edges[index == 0 ? edges.count - 1 : index - 1].reversed.direction
        rays |= (1 << start) | (1 << end)
        var d = (start + 1) % n
        while d != end {
            interior |= 1 << d
            d = (d + 1) % n
        }
    }

    func fits(_ family: Family) -> Bool {
        guard let masks = Self.patterns[family] else { return true }
        return masks.contains { $0 & rays == rays && $0 & interior == 0 }
    }

    // Each integer is an interior angle in units of a lattice turn.
    // In the octagonal case the two decorated forms of the degree-five
    // star coincide after forgetting arrows.
    private static let patterns: [Family: [Int]] = {
        let words: [Family: [[Int]]] = [
            .octagonal: [[2,3,3], [1,2,3,2], [1,2,1,2,2], [1,1,1,2,1,2], [1,1,1,1,1,1,2], [1,1,1,1,1,1,1,1]],
            .socolar: [[3,4,5], [1,4,3,4], [1,3,5,3], [1,3,1,3,4], [1,3,1,3,1,3]],
            .squareTriangle: [[2,2,2,2,2,2], [2,2,2,3,3], [2,2,3,2,3]]
        ]
        var result = [Family: [Int]]()
        for (family, stars) in words {
            let n = family.order
            var masks = Set<Int>()
            for word in stars {
                assert(word.reduce(0, +) == n)
                for start in 0..<n {
                    for orientation in [1, -1] {
                        var mask = 0, ray = start
                        for angle in word {
                            mask |= 1 << ray
                            ray = modulo(ray + orientation * angle, n)
                        }
                        masks.insert(mask)
                    }
                }
            }
            result[family] = masks.sorted()
        }
        return result
    }()
}
