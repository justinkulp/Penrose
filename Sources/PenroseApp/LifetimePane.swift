import SwiftUI
import PenroseCore

struct LifetimePane: View {
    @ObservedObject var stats: LifetimeStatistics
    let style: TileStyle
    @State private var showingTies = false
    @State private var confirmingReset = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text("Lifetime statistics").font(.title3.bold())
                            Spacer()
                            Button {
                                withAnimation { reader.scrollTo("achievements", anchor: .top) }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "trophy.fill").foregroundStyle(.orange)
                                    Text("Lifetime Achievements")
                                    Text("\(stats.earned.count)/\(LifetimeAchievement.allCases.count)")
                                        .foregroundStyle(Color.pine).fontWeight(.semibold)
                                    Image(systemName: "chevron.down").font(.caption)
                                }
                            }
                            .help("Jump to achievements and how to earn them")
                        }
                        placements
                        Divider()
                        AchievementsPane(stats: stats).id("achievements")
                    }
                    .padding(.horizontal, 20).padding(.vertical, 16)
                }
            }
            Divider()
            HStack {
                Toggle("Pause counting and achievements", isOn: Binding(get: { !stats.enabled }, set: { stats.enabled = !$0 }))
                Spacer()
                Button("Reset…") { confirmingReset = true }
                    .disabled(stats.total == 0 && stats.earned.isEmpty && stats.thickRun == 0)
                    .alert("Reset lifetime statistics and achievements?", isPresented: $confirmingReset) {
                        Button("Cancel", role: .cancel) {}
                        Button("Reset", role: .destructive) { stats.reset() }
                    } message: {
                        Text("This permanently clears all counts and achievement progress on this Mac. Your boards stay unchanged.")
                    }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
        .monospacedDigit().frame(height: 542)
    }

    private var placements: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Placed by hand").font(.callout).foregroundStyle(Color.quiet)
                    Text(stats.total.formatted())
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.pine).lineLimit(1).minimumScaleFactor(0.45)
                }.frame(width: 115, alignment: .leading)
                Divider()
                favourite
            }
            .frame(height: 58).padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.mist, in: RoundedRectangle(cornerRadius: 10))

            VStack(spacing: 6) {
                HStack {
                    Text("Tile collection").font(.headline)
                    Spacer()
                    Text("\(stats.discovered) of \(Kind.allCases.count) kinds")
                        .foregroundStyle(Color.pine).fontWeight(.medium)
                }
                ProgressView(value: Double(stats.discovered), total: Double(Kind.allCases.count))
                    .accessibilityLabel("Tile collection")
            }
            VStack(spacing: 0) {
                ForEach(Family.allCases, id: \.self) { family in
                    if family != Family.allCases.first { Divider() }
                    row(family)
                }
            }
            .padding(.horizontal, 11).padding(.vertical, 3)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rule))

            Text("Hover over a tile for its count. All progress stays on this Mac. Each hand placement counts once, even if undone. Pasting and automatic moves don’t count.")
                .font(.callout).foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var favourite: some View {
        let tied = stats.favourites
        return VStack(alignment: .leading, spacing: 4) {
            Text(tied.count > 1 ? "Favourite tiles" : "Favourite tile")
                .font(.callout).foregroundStyle(Color.quiet)
            if let first = tied.first {
                let count = stats.count(first).formatted()
                if tied.count == 1 {
                    HStack(spacing: 9) {
                        thumbnail(first, size: 33)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(first.title)\(first.family == .rhombs ? " rhomb" : "") · \(count)").font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                            Text(first.family.title).font(.callout).foregroundStyle(Color.quiet)
                        }
                    }
                } else {
                    Button { showingTies = true } label: {
                        HStack {
                            Text("\(tied.count) tied at \(count) each").font(.headline)
                            Image(systemName: "chevron.down").font(.caption)
                        }.foregroundStyle(Color.pine)
                    }
                    .buttonStyle(.plain)
                    .help("Show all tied tiles")
                    .popover(isPresented: $showingTies) {
                        ScrollView {
                            VStack(spacing: 0) {
                                ForEach(tied, id: \.self) { kind in
                                    HStack {
                                        thumbnail(kind, size: 23)
                                        Text(kind.title).fontWeight(.medium)
                                        Spacer()
                                        Text(kind.family.title).foregroundStyle(Color.quiet)
                                    }.frame(height: 32)
                                }
                            }
                        }.frame(width: 300, height: min(320, 32 * CGFloat(tied.count))).padding(12)
                    }
                }
            } else {
                Text(stats.enabled ? "Place a tile by hand to start your collection." : "Resume counting to start your collection.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func row(_ family: Family) -> some View {
        HStack(spacing: 6) {
            Text(family.title).lineLimit(1).minimumScaleFactor(0.85)
                .frame(width: 145, alignment: .leading)
            HStack(spacing: 6) {
                ForEach(family.kinds, id: \.self) { kind in
                    let count = stats.count(kind)
                    let label = "\(kind.title) · \(count.formatted())"
                    ZStack {
                        thumbnail(kind, size: 23)
                            .saturation(count == 0 ? 0 : 1).opacity(count == 0 ? 0.3 : 1)
                    }
                    .contentShape(Rectangle()).help(label)
                    .accessibilityElement(children: .ignore).accessibilityLabel(label)
                }
            }
            Spacer(minLength: 0)
            Text(stats.count(in: family).formatted())
                .fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.7)
        }.font(.callout).frame(height: 31)
    }

    private func thumbnail(_ kind: Kind, size: CGFloat) -> some View {
        Miniature(tiles: [Tile(kind, turn: kind.initialTurn)],
                  angle: kind.family.isPenrose ? 18 : 0, style: style)
            .equatable().frame(width: size, height: size)
    }
}
