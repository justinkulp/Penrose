import SwiftUI
import PenroseCore

/// Visible on demand. A hover, marking change or zoom never rescans a board.
struct StatisticsPanel: View {
    @ObservedObject var studio: Studio
    @State private var statistics: PatchStatistics?

    var body: some View {
        VStack(spacing: 5) {
            if let stats = statistics {
                ForEach(studio.family.kinds, id: \.self) { kind in
                    row(kind.title, stats.counts[kind, default: 0].formatted())
                }
                Divider()
                if let link = studio.document.currentConversion {
                    row("Conversion", link.partial ? "Partial copy" : "Complete copy")
                    if !link.omitted.isEmpty {
                        row("Source pieces at risk", "\(link.omitted.count)")
                            .help("These original pieces could not be verified on a round trip.")
                    }
                    if studio.family == link.target {
                        Button("Show preserved source") { studio.switchTo(link.source) }
                            .help("Switch boards without recalculating the original.")
                    }
                }
                if let info = studio.document.migration {
                    row("Imported from", "Format \(info.fromVersion)")
                    let turns = studio.family == .socolar ? info.socolarRotations :
                        (studio.family == .octagonal ? info.octagonalRotations : 0)
                    if turns > 0 {
                        row("Rotations used at import", "\(turns)")
                            .help("These tiles lacked stored markings. The copy used their saved rotations.")
                    }
                }
                row("Holes", stats.holes.formatted())
                    .help("Bounded empty regions, including holes containing islands")
                row("Exposed edges", stats.exposedEdges.formatted())
                    .help("Includes the edges around holes")
                row("Edge defects", stats.edgeDefects.formatted())
                row("Vertex defects", stats.vertexDefects.formatted())
                row("Area", stats.area.formatted(.number.precision(.fractionLength(0...3))) + " u²")
                    .help("One unit is a long edge for kites and darts, a parent edge for C4 and F4, or a tile edge otherwise.")
            } else {
                Text("Counting…").foregroundStyle(Color.quiet)
            }
        }
        .font(.system(size: 12)).monospacedDigit()
        .padding(9).background(Color.ink.opacity(0.035), in: RoundedRectangle(cornerRadius: 7))
        .task(id: studio.boardRevision) {
            let input = studio.tiles, patch = studio.patch
            if input.count < 1024 {
                statistics = PatchStatistics(input, patch: patch)
            } else {
                statistics = nil
                let result = await Task.detached(priority: .utility) {
                    PatchStatistics(input, patch: patch)
                }.value
                if !Task.isCancelled { statistics = result }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Color.quiet)
            Spacer(minLength: 4)
            Text(value).fontWeight(.medium)
        }.accessibilityElement(children: .combine)
    }
}
