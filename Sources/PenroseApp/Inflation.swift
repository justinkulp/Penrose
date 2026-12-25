import Foundation
import PenroseCore

enum Inflation {
    static let stepRange = 1...12
    private static let batchLimit = 100_000

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    // Carry the actual marked result and any warnings through each step.
    static func run(_ input: [Tile], steps: Int) throws -> PatchOperation.Output {
        guard stepRange.contains(steps) else {
            throw Failure("Choose between 1 and \(stepRange.upperBound) inflation steps.")
        }
        guard let family = input.first?.kind.family else { throw Failure("Place some tiles first.") }
        try Task.checkCancellation()
        var issues = [String]()
        var previousHoles: Int?
        func advance(_ tiles: [Tile], step: Int) throws -> [Tile] {
            let result = try TilingTransform.inflationPreview(tiles)
            let prefix = steps == 1 ? "" : "Step \(step). "
            if let warning = result.warning, !issues.contains(where: { $0.hasSuffix(warning) }) {
                issues.append(prefix + warning)
            }
            // Finishing a rim can also seal an open notch into a new hole.
            let before = previousHoles ?? PatchStatistics(tiles, patch: Patch(tiles)).holes
            let after = PatchStatistics(result.tiles, patch: Patch(result.tiles)).holes
            if before != after {
                issues.append(prefix + "Inflation changes the number of holes from \(before) to \(after).")
            }
            previousHoles = after
            return result.tiles
        }
        func output(_ tiles: [Tile]) -> PatchOperation.Output {
            PatchOperation.Output(tiles: tiles, warning: issues.isEmpty ? nil : issues.joined(separator: " "))
        }
        if steps == 1 { return output(try advance(input, step: 1)) }

        // Covering the magnified source needs at least N × (min area / max
        // area) × λ^(2k) children, even if every child has maximal area.
        let areaRatio: Double
        switch family {
        case .rhombs, .kites: areaRatio = 1 / Double(family.inflation)
        case .octagonal: areaRatio = 1 / sqrt(2)
        case .socolar: areaRatio = 1 / (3 * sqrt(3))
        case .squareTriangle: areaRatio = sqrt(3) / 4
        case .boyleC4, .boyleF4: throw Failure("Inflation is unavailable for this tile set.")
        }
        let tooLarge = Failure("This preview would exceed \(batchLimit.formatted()) tiles. Choose fewer steps or start with a smaller patch.")
        var current = input
        for step in 1...steps {
            try Task.checkCancellation()
            let remaining = steps - step + 1
            let growth = pow(Double(family.inflation), Double(2 * remaining))
            guard Double(current.count) * areaRatio * growth <= Double(batchLimit) + 1e-6 else { throw tooLarge }
            do {
                current = try advance(current, step: step)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw Failure("Step \(step) of \(steps) failed. \(error.localizedDescription)")
            }
            // Completing the rim can add more tiles than the area bound predicts.
            guard current.count <= batchLimit else { throw tooLarge }
        }
        try Task.checkCancellation()
        return output(current)
    }
}
