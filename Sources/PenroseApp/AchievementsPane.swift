import SwiftUI

/// Display the full collection, including the goals for unearned achievements.
struct AchievementsPane: View {
    @ObservedObject var stats: LifetimeStatistics

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Lifetime Achievements").font(.title3.bold())
                Spacer()
                Text("\(stats.earned.count) of \(LifetimeAchievement.allCases.count) earned")
                    .font(.callout).foregroundStyle(Color.pine)
            }
            VStack(spacing: 0) {
                ForEach(LifetimeAchievement.allCases) { achievement in
                    if achievement != LifetimeAchievement.allCases.first { Divider() }
                    row(achievement)
                }
            }
            .padding(.horizontal, 12)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rule))
        }
    }

    private func row(_ achievement: LifetimeAchievement) -> some View {
        let earned = stats.earned.contains(achievement)
        let color = accent(achievement)
        return HStack(spacing: 11) {
            Image(systemName: achievement.symbol)
                .font(.system(size: 17, weight: .medium)).foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(achievement.title).font(.headline)
                    Spacer(minLength: 0)
                    if earned {
                        Label("Earned", systemImage: "checkmark.seal.fill")
                            .font(.caption.bold()).foregroundStyle(Color.pine)
                    } else {
                        Text(achievement == .plotThickens ? "Not yet · \(stats.thickRun)/100" : "Not yet")
                            .font(.caption).foregroundStyle(Color.quiet)
                    }
                }
                Text(achievement.goal).font(.callout).foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func accent(_ achievement: LifetimeAchievement) -> Color {
        switch achievement {
        case .goldenRatioed: return Color(red: 0.68, green: 0.41, blue: 0.01)
        case .longDecember: return .pine
        case .thisIsFine: return .warning
        case .plotThickens: return .indigo
        case .peerReview: return .purple
        case .meantToDoThat: return Color(red: 0.04, green: 0.39, blue: 0.66)
        }
    }
}
