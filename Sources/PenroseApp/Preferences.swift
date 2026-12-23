import SwiftUI
import Combine
import PenroseCore

enum CheerMode: String, Codable {
    case automatic, on, off

    func isEnabled(on date: Date, timeZone: TimeZone = .current) -> Bool {
        switch self {
        case .on: return true
        case .off: return false
        case .automatic:
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let month = calendar.component(.month, from: date)
            let day = calendar.component(.day, from: date)
            return (month == 12 && day >= 23) || (month == 1 && day <= 2)
        }
    }
}

/// Display and input preferences belong to this Mac, independently of saved boards.
@MainActor final class Preferences: ObservableObject {
    @Published var scrollToCycle: Bool { didSet { persist() } }
    @Published var dots: Bool { didSet { persist() } }
    @Published var style: TileStyle { didSet { persist() } }

    @Published var cheerMode: CheerMode { didSet { persist(); refreshCheer() } }
    @Published private(set) var cheerEnabled: Bool
    private var dateChanges: AnyCancellable?

    private struct State: Codable {
        var scrollToCycle = true
        var dots = true
        var style = TileStyle()
        var cheerMode: CheerMode?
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
        let mode: CheerMode = restore ? (state.cheerMode ?? .automatic) : .off
        cheerMode = mode
        cheerEnabled = mode.isEnabled(on: Date())
    }

    /// Observe the local day even when the board window is closed. Isolated
    /// checks can exercise the setting without changing the running Dock icon.
    func startCheer() {
        guard savesChanges, dateChanges == nil else { return }
        let events: [Notification.Name] = [.NSCalendarDayChanged, .NSSystemTimeZoneDidChange, .NSSystemClockDidChange]
        let local = events.map { NotificationCenter.default.publisher(for: $0) }
        let wake = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
        dateChanges = Publishers.MergeMany(local + [wake])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshCheer() }
        refreshCheer(forceIcon: true)
    }

    private func refreshCheer(forceIcon: Bool = false) {
        let enabled = cheerMode.isEnabled(on: Date())
        if enabled != cheerEnabled { cheerEnabled = enabled }
        else if !forceIcon { return }
        guard dateChanges != nil else { return }
        NSApp.applicationIconImage = enabled ? Self.cheerIcon : nil
    }

    private static let cheerIcon: NSImage? = {
        if let url = Bundle.main.url(forResource: "Cheer", withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        #if DEBUG
        // swift run has no .app bundle. Omit the source path from release binaries.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return NSImage(contentsOf: root.appendingPathComponent("Resources/Cheer.png"))
        #else
        return nil
        #endif
    }()

    private func persist() {
        guard savesChanges else { return }
        let state = State(scrollToCycle: scrollToCycle, dots: dots, style: style, cheerMode: cheerMode)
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
            Text("Scroll over an edge to cycle fits. Hold Space while scrolling to pan instead. Tab cycles with either setting.")
                .font(.callout).foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 5)
            Picker("Cheer mode", selection: $preferences.cheerMode) {
                Text("Automatic").tag(CheerMode.automatic)
                Text("On").tag(CheerMode.on)
                Text("Off").tag(CheerMode.off)
            }.pickerStyle(.segmented)
            Text("Automatic adds seasonal decorations and a festive Dock icon from December 23 through January 2.")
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
            Text("Boyle-Steinhardt C4 and F4").font(.headline)
            HStack(spacing: 24) {
                ColorPicker("Red pattern", selection: lineColor(red: true), supportsOpacity: false)
                ColorPicker("Blue pattern", selection: lineColor(red: false), supportsOpacity: false)
            }
            .disabled(preferences.style.monochromeBars)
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

    private func lineColor(red: Bool) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: preferences.style.barColor(red: red)) },
            set: { preferences.style.setBarColor(NSColor($0), red: red) }
        )
    }

    private func palette(_ kind: Kind) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: preferences.style.color(kind)) },
            set: { preferences.style.setColor(NSColor($0), for: kind) }
        )
    }
}
