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
    case general, controls, appearance, lifetime, updates
}

/// Display and input preferences belong to this Mac, independently of saved boards.
@MainActor final class Preferences: ObservableObject {
    let lifetime: LifetimeStatistics
    @Published var scrollToCycle: Bool { didSet { persist() } }
    @Published var controls: Controls { didSet { persist() } }
    @Published var showTips: Bool { didSet { persist() } }
    @Published var showShortcutLabels: Bool { didSet { persist() } }
    @Published var dots: Bool { didSet { persist() } }
    @Published var style: TileStyle { didSet { persist() } }
    @Published var cheerEnabled: Bool { didSet { persist() } }
    @Published var dockIcon: CheerMode { didSet { persist(); refreshDockIcon() } }

    @Published fileprivate var selectedTab = PreferenceTab.general
    private var dateChanges: AnyCancellable?

    @Published fileprivate var colorFamily: Family = .rhombs

    #if DEBUG
    func selectControls() { selectedTab = .controls }
    func selectLifetime() { selectedTab = .lifetime }
    #endif

    func selectAppearance(for family: Family) {
        colorFamily = family
        selectedTab = .appearance
    }

    func resetColors(for family: Family) {
        var updated = style
        for kind in family.kinds { updated.resetColor(for: kind) }
        updated.resetLines(for: family)
        style = updated
    }

    private struct State: Codable {
        var scrollToCycle = true
        var dots = true
        var style = TileStyle()
        // The v1 key now controls the Dock icon. An explicit On in v1
        // also opts into the skin until the user sets it separately.
        var cheerMode: CheerMode?
        var cheerEnabled: Bool?
        var controlKeys: [String: String]?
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
        lifetime = LifetimeStatistics(defaults: savesChanges ? .standard : nil)
        let state = data.flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
        scrollToCycle = state.scrollToCycle
        dots = state.dots
        style = state.style
        controls = Controls(overrides: state.controlKeys ?? [:])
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
                          cheerEnabled: cheerEnabled, controlKeys: controls.overrides, showTips: showTips,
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
    let family: Family
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            preferences.selectAppearance(for: family)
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
    var currentFamily: Family = .rhombs
    var octagonalA1 = true
    var socolarA1 = true

    var body: some View {
        TabView(selection: $preferences.selectedTab) {
            general.tabItem { Label("General", systemImage: "gearshape") }
                .tag(PreferenceTab.general)
            ControlsPane(preferences: preferences)
                .tabItem { Label("Controls", systemImage: "keyboard") }
                .tag(PreferenceTab.controls)
            appearance.tabItem { Label("Appearance", systemImage: "paintpalette") }
                .tag(PreferenceTab.appearance)
            LifetimePane(stats: preferences.lifetime, style: preferences.style)
                .tabItem { Label("Lifetime", systemImage: "chart.bar") }
                .tag(PreferenceTab.lifetime)
            UpdatePane(updates: updates)
                .tabItem { Label("Updates", systemImage: "arrow.down.circle") }
                .tag(PreferenceTab.updates)
        }
        .onChange(of: currentFamily, initial: true) {
            if preferences.colorFamily != currentFamily { preferences.colorFamily = currentFamily }
        }
        .frame(width: 440)
        .foregroundStyle(Color.ink)
        .tint(.pine)
        .preferredColorScheme(.light)
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 9) {
            Toggle("Scroll to cycle through placements", isOn: $preferences.scrollToCycle)
            Text("Scroll over an edge to cycle fits. Hold Space while scrolling to pan instead. \(preferences.controls.label(.nextFit)) cycles with either setting.")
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

    private var allBoards: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("All boards").font(.headline)
            HStack(spacing: 10) {
                Text("Outline width")
                Slider(value: $preferences.style.outlineWidth, in: 0.5...3, step: 0.05)
                    .accessibilityLabel("Outline width")
                Text("\(preferences.style.outlineWidth, specifier: "%.2f") pt")
                    .monospacedDigit().foregroundStyle(Color.quiet)
            }
            HStack(spacing: 24) {
                Toggle("Show dot grid", isOn: $preferences.dots)
                Toggle("Cheer mode", isOn: $preferences.cheerEnabled)
                    .help("Gingerbread background on all boards, with trees and holly on Penrose rhombs.")
            }
        }
    }

    private func tileColors(_ family: Family) -> some View {
        VStack(spacing: 4) {
            ForEach(family.kinds, id: \.self) { kind in
                let name = kind == .f4Dodecagon ? "Vertex (dodecagon)" : kind.title
                HStack(spacing: 10) {
                    Miniature(tiles: [Tile(kind, turn: kind.initialTurn)],
                              angle: family.isPenrose ? 18 : 0, style: preferences.style)
                        .equatable().frame(width: 28, height: 22)
                    Text(name)
                    Spacer()
                    ColorPicker("\(name) fill color", selection: palette(kind), supportsOpacity: false)
                        .labelsHidden()
                    Button("Reset") { preferences.style.resetColor(for: kind) }
                        .controlSize(.small)
                        .disabled(!preferences.style.hasCustomColor(kind))
                        .accessibilityLabel("Reset \(name) color")
                        .help("Restore the default color for \(name).")
                }
            }
        }
    }

    private var appearance: some View {
        let family = preferences.colorFamily
        let style = preferences.style
        return VStack(alignment: .leading, spacing: 14) {
            allBoards
            Divider()
            HStack {
                Text("Tiling colors").font(.headline)
                Spacer()
                Menu {
                    Picker("Tiling", selection: $preferences.colorFamily) {
                        ForEach(Family.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.pickerStyle(.inline)
                } label: {
                    HStack(spacing: 7) {
                        Text(family.title)
                        Image(systemName: "chevron.up.chevron.down").font(.caption.bold())
                    }
                    .fontWeight(.medium).foregroundStyle(Color.pine)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.mist, in: RoundedRectangle(cornerRadius: 7))
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Tiling colors for " + family.title)
                .help("Choose the tiling whose fills and lines you want to edit.")
            }
            tileColors(family)
            lineColors(family).id(family)
            Divider()
            HStack {
                Button("Reset All") {
                    preferences.style = TileStyle()
                    preferences.dots = true
                    preferences.cheerEnabled = false
                }
                .disabled(style == TileStyle() && preferences.dots && !preferences.cheerEnabled)
                .help("Restore all tiling colors, outline width, dot grid and Cheer mode.")
                Spacer()
                Button("Reset Tiling Colors") { preferences.resetColors(for: family) }
                    .disabled(!style.hasCustomLines(family) && !family.kinds.contains(where: style.hasCustomColor))
                    .help("Restore the original fills and lines for \(family.title).")
            }
        }
        .padding(24)
    }

    private func lineColors(_ family: Family) -> some View {
        let monochrome = Binding(get: { preferences.style.isMonochrome(family) },
                                 set: { preferences.style.setMonochrome($0, for: family) })
        let diagonals = family == .octagonal && !octagonalA1
        let edges = family == .squareTriangle || (family == .socolar && !socolarA1)
        let title = diagonals ? "Square diagonals" : (edges ? "Edge directions" : "Ammann lines")
        // Ammann indices specify normals. Edge and diagonal overlays use tangents.
        // Penrose boards are displayed with an additional 18° rotation.
        let offset = (edges || diagonals) ? 0 : (family.isPenrose ? 108 : 90)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title).fontWeight(.semibold)
                Spacer()
                Toggle("Monochrome", isOn: monochrome)
                    .help("Draw lines in black for this tiling. Saved colors are preserved.")
            }
            HStack(spacing: 8) {
                if family.isBoyle {
                    ColorPicker("Red pattern", selection: lineColor(0, for: family), supportsOpacity: false)
                    Spacer()
                    ColorPicker("Blue pattern", selection: lineColor(1, for: family), supportsOpacity: false)
                } else {
                    ForEach(0..<family.lineColorCount, id: \.self) { slot in
                        let degrees = slot * family.degrees
                        let index = ((degrees + 180 - offset) % 180) / family.degrees
                        VStack(spacing: 3) {
                            ColorPicker("\(degrees)° lines", selection: lineColor(index, for: family), supportsOpacity: false)
                                .labelsHidden()
                            Text("\(degrees)°").font(.caption).foregroundStyle(Color.quiet)
                        }
                        .frame(maxWidth: .infinity)
                        .help("\(degrees)° counterclockwise from horizontal")
                    }
                }
            }
            .disabled(monochrome.wrappedValue)
        }
    }

    private func lineColor(_ index: Int, for family: Family) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: preferences.style.lineColor(index, for: family)) },
            set: { preferences.style.setLineColor(NSColor($0), at: index, for: family) }
        )
    }

    private func palette(_ kind: Kind) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: preferences.style.color(kind)) },
            set: { preferences.style.setColor(NSColor($0), for: kind) }
        )
    }
}
