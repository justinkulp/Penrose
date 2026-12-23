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

private enum PreferenceTab: Hashable {
    case general, appearance, updates
}

/// Display and input preferences belong to this Mac, independently of saved boards.
@MainActor final class Preferences: ObservableObject {
    @Published var scrollToCycle: Bool { didSet { persist() } }
    @Published var qeRotation: Bool { didSet { persist() } }
    @Published var showTips: Bool { didSet { persist() } }
    @Published var showShortcutLabels: Bool { didSet { persist() } }
    @Published var dots: Bool { didSet { persist() } }
    @Published var style: TileStyle { didSet { persist() } }
    @Published var cheerEnabled: Bool { didSet { persist() } }
    @Published var dockIcon: CheerMode { didSet { persist(); refreshDockIcon() } }

    @Published fileprivate var selectedTab = PreferenceTab.general
    private var dateChanges: AnyCancellable?

    private struct State: Codable {
        var scrollToCycle = true
        var dots = true
        var style = TileStyle()
        // The v1 key now controls the Dock icon. An explicit On in v1
        // also opts into the skin until the user sets it separately.
        var cheerMode: CheerMode?
        var cheerEnabled: Bool?
        var qeRotation: Bool?
        var showTips: Bool?
        var showShortcutLabels: Bool?
    }

    private static let key = "Penrose.preferences.v1"
    private let savesChanges: Bool

    convenience init(restore: Bool = true) {
        let data = restore ? UserDefaults.standard.data(forKey: Self.key) : nil
        self.init(snapshot: data, savesChanges: restore)
    }

    init(snapshot data: Data?, savesChanges: Bool = false) {
        self.savesChanges = savesChanges
        let state = data.flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
        scrollToCycle = state.scrollToCycle
        dots = state.dots
        style = state.style
        qeRotation = state.qeRotation ?? false
        showTips = state.showTips ?? true
        showShortcutLabels = state.showShortcutLabels ?? true
        dockIcon = state.cheerMode ?? .automatic
        cheerEnabled = state.cheerEnabled ?? (state.cheerMode == .on)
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
            .sink { [weak self] _ in self?.refreshDockIcon() }
        refreshDockIcon()
    }

    private func refreshDockIcon() {
        guard dateChanges != nil else { return }
        NSApp.applicationIconImage = dockIcon.isEnabled(on: Date()) ? Self.cheerIcon : nil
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

    var snapshot: Data? {
        let state = State(scrollToCycle: scrollToCycle, dots: dots, style: style, cheerMode: dockIcon,
                          cheerEnabled: cheerEnabled, qeRotation: qeRotation, showTips: showTips,
                          showShortcutLabels: showShortcutLabels)
        return try? JSONEncoder().encode(state)
    }

    private func persist() {
        guard savesChanges, let data = snapshot else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}

struct AppearanceLink: View {
    let preferences: Preferences
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            preferences.selectedTab = .appearance
            openSettings()
        } label: {
            Label("Appearance", systemImage: "paintpalette")
        }
        .help("Tile colors, outlines, line patterns and Cheer mode")
    }
}

struct PreferencePane: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var updates: Updates

    var body: some View {
        TabView(selection: $preferences.selectedTab) {
            general.tabItem { Label("General", systemImage: "gearshape") }
                .tag(PreferenceTab.general)
            appearance.tabItem { Label("Appearance", systemImage: "paintpalette") }
                .tag(PreferenceTab.appearance)
            UpdatePane(updates: updates)
                .tabItem { Label("Updates", systemImage: "arrow.down.circle") }
                .tag(PreferenceTab.updates)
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
            Toggle("Use Q and E to rotate left and right", isOn: $preferences.qeRotation)
            Text("With Q and E enabled, press X to erase. R and Shift-R still rotate.")
                .font(.callout).foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 5)
            Toggle("Show contextual tips", isOn: $preferences.showTips)
            Toggle("Show shortcut labels", isOn: $preferences.showShortcutLabels)
                .help("Hide the key labels on the toolbar and tile palette. Shortcuts still work.")
            Divider().padding(.vertical, 5)
            Picker("Festive Dock icon", selection: $preferences.dockIcon) {
                Text("Automatic").tag(CheerMode.automatic)
                Text("On").tag(CheerMode.on)
                Text("Off").tag(CheerMode.off)
            }.pickerStyle(.segmented)
            Text("Automatic changes the icon from December 23 through January 2. For tile decorations, turn on Cheer mode in Appearance.")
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
            Text("Boyle’s C4 and F4 line patterns").font(.headline)
            HStack(spacing: 24) {
                ColorPicker("Red pattern", selection: lineColor(red: true), supportsOpacity: false)
                ColorPicker("Blue pattern", selection: lineColor(red: false), supportsOpacity: false)
            }
            .disabled(preferences.style.monochromeBars)
            Divider()
            Toggle("Cheer mode", isOn: $preferences.cheerEnabled)
            Text("Add trees and holly to Penrose rhombs and a gingerbread background to the board.")
                .font(.callout).foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                Spacer()
                Button("Reset Appearance") {
                    preferences.style = TileStyle()
                    preferences.dots = true
                    preferences.cheerEnabled = false
                }
                .disabled(preferences.style == TileStyle() && preferences.dots && !preferences.cheerEnabled)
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
