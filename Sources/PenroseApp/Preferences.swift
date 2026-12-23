import SwiftUI
import PenroseCore

/// Display and input preferences belong to this Mac, independently of saved boards.
@MainActor final class Preferences: ObservableObject {
    @Published var scrollToCycle: Bool { didSet { persist() } }
    @Published var dots: Bool { didSet { persist() } }
    @Published var style: TileStyle { didSet { persist() } }

    private struct State: Codable {
        var scrollToCycle = true
        var dots = true
        var style = TileStyle()
    }

    private static let key = "Penrose.preferences.v1"
    private let savesChanges: Bool

    init(restore: Bool = true) {
        savesChanges = restore
        let data = restore ? UserDefaults.standard.data(forKey: Self.key) : nil
        let state = data.flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
        scrollToCycle = state.scrollToCycle
        dots = state.dots
        style = state.style
    }

    private func persist() {
        guard savesChanges else { return }
        let state = State(scrollToCycle: scrollToCycle, dots: dots, style: style)
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}

struct PreferencePane: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var updates: Updates

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            appearance.tabItem { Label("Appearance", systemImage: "paintpalette") }
            UpdatePane(updates: updates)
                .tabItem { Label("Updates", systemImage: "arrow.down.circle") }
        }
        .frame(width: 440)
        .foregroundStyle(Color.ink)
        .tint(.pine)
        .preferredColorScheme(.light)
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 9) {
            Toggle("Scroll to cycle through placements", isOn: $preferences.scrollToCycle)
            Text("When several tiles fit an edge, scroll vertically over it to preview each choice. Tab works with either setting.")
                .font(.callout).foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 14) {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    Text("Thick, kite, square")
                    ColorPicker("Thick, kite, square", selection: palette(.thick), supportsOpacity: false)
                        .labelsHidden()
                }
                GridRow {
                    Text("Thin, dart, rhomb, triangle")
                    ColorPicker("Thin, dart, rhomb, triangle", selection: palette(.thin), supportsOpacity: false)
                        .labelsHidden()
                }
                GridRow {
                    Text("Hexagon")
                    ColorPicker("Hexagon", selection: palette(.hexagon), supportsOpacity: false)
                        .labelsHidden()
                }
                GridRow {
                    Text("Outline width")
                    HStack(spacing: 8) {
                        Slider(value: $preferences.style.outlineWidth, in: 0.5...3, step: 0.05)
                            .accessibilityLabel("Outline width")
                        Text("\(preferences.style.outlineWidth, specifier: "%.2f") pt")
                            .monospacedDigit().foregroundStyle(Color.quiet)
                    }
                }
            }
            Divider()
            Toggle("Show dot grid", isOn: $preferences.dots)
            Toggle("Monochrome lines", isOn: $preferences.style.monochromeBars)
            Divider()
            HStack {
                Spacer()
                Button("Reset Appearance") {
                    preferences.style = TileStyle()
                    preferences.dots = true
                }
                .disabled(preferences.style == TileStyle() && preferences.dots)
            }
        }
        .padding(24)
    }

    private func palette(_ kind: Kind) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: preferences.style.color(kind)) },
            set: { preferences.style.setColor(NSColor($0), for: kind) }
        )
    }
}
