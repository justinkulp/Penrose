import SwiftUI
import PenroseCore

@main struct PenroseApplication: App {
    @StateObject private var studio = Studio(restore: !CommandLine.arguments.contains("--check-ui"))

    @StateObject private var updates = Updates()

    var body: some Scene {
        Window("Penrose", id: "table") {
            Workbench(studio: studio, updates: updates)
                .focusedSceneObject(studio)
                .frame(minWidth: 860, minHeight: 622)
                .ignoresSafeArea()
                .preferredColorScheme(.light)
                .onAppear {
                    #if DEBUG
                    if CommandLine.arguments.contains("--check-ui") {
                        // Exercise the real handlers directly. Keep physical clicks
                        // and other apps' focus out of this isolated workspace.
                        studio.canvas?.window?.ignoresMouseEvents = true
                        studio.canvas?.window?.orderBack(nil)
                        // Run from a timer so the checks can pump the main queue
                        // while waiting for background boundary analysis.
                        let model = studio
                        Timer.scheduledTimer(withTimeInterval: 0.9, repeats: false) { _ in
                            MainActor.assumeIsolated { checkInterface(model) }
                        }
                        return
                    }
                    #endif
                    NSApp.setActivationPolicy(.regular)
                    studio.preferences.startCheer()
                    NSApp.activate(ignoringOtherApps: true)
                    DispatchQueue.main.async { studio.importEarlierSession(onLaunch: true) }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 740)
        .commands {
            TableCommands(studio: studio, preferences: studio.preferences)
            #if PENROSE_SPARKLE
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…", action: updates.check).disabled(!updates.canCheck)
            }
            #endif
        }
        Settings {
            PreferencePane(preferences: studio.preferences, updates: updates, currentFamily: studio.family,
                           octagonalA1: studio.document.usesA1(.octagonal), socolarA1: studio.document.usesA1(.socolar))
                .preferredColorScheme(.light).tint(.pine)
        }
    }
}

private struct TableCommands: Commands {
    @ObservedObject var studio: Studio
    @FocusedObject private var focusedTable: Studio?
    @ObservedObject var preferences: Preferences
    private var keys: Controls { preferences.controls }
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Tab") { studio.newTab() }.keyboardShortcut(keys.menu(.newTab)).disabled(!studio.canChangeTabs)
            if studio.tabCount > 1 && focusedTable === studio {
                Button("Close Tab") { studio.closeTab(studio.activeTabID) }
                    .keyboardShortcut("w").disabled(!studio.canChangeTabs)
            }
            Button("Open Boards…") { studio.open() }.keyboardShortcut(keys.menu(.open))
            if studio.hasEarlierSession {
                Button("Import Earlier Session…") { studio.importEarlierSession() }
                    .disabled(!studio.canChangeTabs)
            }
            Menu("Open Recent") {
                ForEach(studio.recent, id: \.self) { url in
                    Button(url.lastPathComponent) { studio.openBoard(url) }
                }
                Divider()
                Button("Clear Menu") { studio.clearRecent() }
            }.disabled(studio.recent.isEmpty)
            Button("Browse Folder…") { studio.chooseFolder() }
            Button("Save Boards As…") { studio.save() }.keyboardShortcut(keys.menu(.save))
            Button("Export Copy for 0.9.5…") { studio.exportLegacyCopy() }
                .disabled(!studio.canChangeTabs)
            Button("Revert to Saved") { studio.revertToSaved() }
                .disabled(studio.lastBoard == nil || !studio.canChangeTabs)
        }
        CommandGroup(replacing: .printItem) {
            Button("Export Figure…") { studio.export() }
                .keyboardShortcut(keys.menu(.export)).disabled(studio.tiles.isEmpty)
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { studio.undo() }.keyboardShortcut("z").disabled(!studio.canUndo)
            Button("Redo") { studio.redo() }.keyboardShortcut("z", modifiers: [.command,.shift]).disabled(!studio.canRedo)
        }
        CommandMenu("Patch") { PatchActions(studio: studio) }
        CommandMenu("Tiles") {
            Picker("Tile Family", selection: Binding(get: { studio.family }, set: { studio.switchTo($0) })) {
                ForEach(Family.allCases, id: \.self) { family in Text(family.title).tag(family) }
            }
            Divider()
            ForEach(studio.family.kinds, id: \.self) { kind in
                Button("Choose \(kind.title)") { studio.choose(kind) }
            }
            Divider()
            Button("Rotate Left \(studio.family.degrees)°") { studio.rotate(1) }.keyboardShortcut(keys.menu(.menuRotateLeft))
            Button("Rotate Right \(studio.family.degrees)°") { studio.rotate(-1) }.keyboardShortcut(keys.menu(.menuRotateRight))
            if studio.family.isBoyle {
                Button(studio.selected == nil ? "Flip Brush (\(keys.label(.flip)))" : "Flip Selected Tile (\(keys.label(.flip)))", action: studio.flip)
                    .disabled(!studio.canFlip)
            }
            Button(studio.selectedIndices.count > 1 ? "Remove Selected Tiles" : "Remove Tile") {
                studio.removeSelection()
            }.disabled(studio.selectedIndices.isEmpty)
            Button("Inspect Selection (\(keys.label(.inspect)))…", action: studio.inspectSelection)
                .disabled(studio.selectedIndices.isEmpty)
            if studio.family.isBoyle {
                Divider()
                Toggle("Red Ammann pattern", isOn: Binding(get: { studio.document.redBars },
                                                           set: { studio.set(\.redBars, $0) }))
                Toggle("Blue Ammann pattern", isOn: Binding(get: { studio.document.blueBars },
                                                            set: { studio.set(\.blueBars, $0) }))
            }
            Divider()
            ForEach(Example.choices(studio.family), id: \.self) { example in
                Button("Load \(example.rawValue)") { studio.start(example) }
            }
        }
        CommandGroup(after: .toolbar) {
            Button("Show Previous Tab") { studio.cycleTab(-1) }
                .keyboardShortcut(keys.menu(.previousTab))
                .disabled(studio.tabCount < 2 || !studio.canChangeTabs)
            Button("Show Next Tab") { studio.cycleTab(1) }
                .keyboardShortcut(keys.menu(.nextTab))
                .disabled(studio.tabCount < 2 || !studio.canChangeTabs)
            Divider()
            Button(studio.showingBoards ? "Show Tile Palette" : "Show Boards") {
                studio.toggleBoards()
            }.keyboardShortcut(keys.menu(.boards))
            Button("Fit All Tiles") { studio.canvas?.fit() }.keyboardShortcut(keys.menu(.menuFit))
            Button("Zoom In") { studio.canvas?.zoom(by: 1.2) }.keyboardShortcut(keys.menu(.menuZoomIn))
            Button("Zoom Out") { studio.canvas?.zoom(by: 1/1.2) }.keyboardShortcut(keys.menu(.menuZoomOut))
        }
        CommandGroup(replacing: .help) {
            Button("Penrose Help") { studio.helpVisible = true }.keyboardShortcut(keys.menu(.menuHelp))
        }
    }
}

extension Color {
    static let ink = Color(red: 0.09, green: 0.19, blue: 0.23)
    static let pine = Color(red: 0.02, green: 0.40, blue: 0.38)
    static let mist = Color(red: 0.90, green: 0.95, blue: 0.94)
    static let quiet = Color(red: 0.35, green: 0.40, blue: 0.42)
    static let rule = Color.ink.opacity(0.13)
    static let shell = Color(red: 0.997, green: 0.995, blue: 0.984)
    static let warning = Color(red: 0.71, green: 0.17, blue: 0.12)
}

/// Key labels are passive. The tabletop handles single-letter keys so
/// typing in a sheet or another window does not select tiles or tools.
struct ShortcutBadge: View {
    let key: String
    var active = false

    var body: some View {
        let ink: Color = active ? .white : .quiet
        Text(key)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(ink)
            .padding(.horizontal, 3).frame(minWidth: 17, minHeight: 17)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(ink.opacity(active ? 0.48 : 0.31)))
            .fixedSize().accessibilityHidden(true)
    }
}

struct IconButton: View {
    let icon: String
    let label: String
    let action: () -> Void
    @State private var over = false
    @Environment(\.isEnabled) private var enabled

    init(_ icon: String, _ label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 31, height: 30)
                .background(over && enabled ? Color.ink.opacity(0.065) : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .accessibilityLabel(label)
        .help(label)
    }
}

struct Workbench: View {
    private static let logo = Example.decagon.tiles(.rhombs)
    @ObservedObject var studio: Studio
    @ObservedObject var updates: Updates
    private var keys: Controls { studio.preferences.controls }

    var body: some View {
        VStack(spacing: 0) {
            header
            Color.rule.frame(height: 1)
            WorkspaceTabBar(studio: studio)
            HStack(spacing: 0) {
                Group {
                    if studio.showingBoards { BoardShelf(studio: studio) }
                    else { Palette(studio: studio) }
                }.frame(width: 245)
                Color.rule.frame(width: 1)
                VStack(spacing: 0) {
                    if studio.analysisEnabled {
                        FitBar(studio: studio)
                        Color.rule.frame(height: 1)
                    }
                    CanvasHost(studio: studio)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                        .overlay(alignment: .bottomTrailing) {
                            if studio.showsWelcome {
                                WelcomeCard(updates: updates) { studio.showsWelcome = false }
                                    .padding(16)
                            }
                        }
                    Color.rule.frame(height: 1)
                    footer
                }
            }
        }
        .foregroundStyle(Color.ink)
        .background(Color.shell)
        .tint(.pine)
        .dropDestination(for: URL.self) { urls, _ in
            var handled = false
            for url in urls where url.isFileURL {
                if url.hasDirectoryPath { studio.browse(url) }
                else if url.pathExtension.lowercased() == "json" { studio.openBoard(url) }
                else { continue }
                handled = true
            }
            return handled
        }
        .sheet(isPresented: $studio.holesVisible) { HolePane(studio: studio) }
        .sheet(isPresented: $studio.decapodVisible) { DecapodSheet(studio: studio) }
        .sheet(item: $studio.operation) { TransformSheet(studio: studio, operation: $0) }
        .sheet(isPresented: $studio.helpVisible) { Guide(controls: keys) }
        .sheet(isPresented: Binding(get: { studio.inspection != nil }, set: { if !$0 { studio.inspection = nil } })) {
            if let tiles = studio.inspection {
                Inspector(tiles: tiles, style: studio.preferences.style,
                          redBars: studio.document.redBars, blueBars: studio.document.blueBars,
                          marks: studio.document.marks)
                    .background(Color.shell)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Miniature(tiles: Self.logo, angle: 18).equatable()
                    .frame(width: 32, height: 32)
                Text("Penrose").font(.system(size: 20, weight: .semibold, design: .rounded))
                    .tracking(-0.4)
            }
            .padding(.leading, 87)
            .frame(width: 245, alignment: .leading)
            HStack(spacing: 3) {
                IconButton("arrow.uturn.backward", "Undo  ⌘Z") { studio.undo() }.disabled(!studio.canUndo)
                IconButton("arrow.uturn.forward", "Redo  ⇧⌘Z") { studio.redo() }.disabled(!studio.canRedo)
            }
            .padding(.leading, 14)
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                tools(compact: false)
                tools(compact: true)
            }
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                IconButton("sidebar.left", "Boards or tile palette  \(keys.label(.boards))") { studio.toggleBoards() }
                IconButton("folder", "Open boards  \(keys.label(.open))") { studio.open() }
                IconButton("square.and.arrow.down", "Save boards as JSON  \(keys.label(.save))") { studio.save() }
                IconButton("square.and.arrow.up", "Export PDF or SVG  \(keys.label(.export))") {
                    studio.export()
                }.disabled(studio.tiles.isEmpty)
                Color.rule.frame(width: 1, height: 19).padding(.horizontal, 6)
                SettingsLink {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 31, height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Settings  ⌘,").accessibilityLabel("Settings")
                IconButton("questionmark.circle", "Help & shortcuts  \(keys.label(.menuHelp))") { studio.helpVisible = true }
            }.padding(.trailing, 15)
        }.frame(height: 59)
    }

    private func tools(compact: Bool) -> some View {
        let keys = studio.preferences.showShortcutLabels
        return HStack(spacing: compact ? 1 : 3) {
            ForEach(Tool.allCases, id: \.self) { tool in
                let active = studio.tool == tool
                let key = studio.preferences.shortcut(for: tool)
                Button { studio.use(tool) } label: {
                    HStack(spacing: compact ? 2 : 5) {
                        Image(systemName: tool.icon)
                        Text(tool.rawValue)
                        if keys {
                            ShortcutBadge(key: key, active: active)
                        }
                    }
                    .font(.system(size: compact ? 12 : 13, weight: .medium))
                    .padding(.horizontal, compact ? 4 : (keys ? 8 : 13))
                    .frame(height: 31).fixedSize()
                    .foregroundStyle(active ? .white : Color.quiet)
                    .background(active ? Color.pine : .clear, in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tool.rawValue)
                .accessibilityAddTraits(active ? .isSelected : [])
                .help("\(tool.rawValue)  \(key)")
            }
        }
        .padding(3).background(Color.ink.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
    }

    private var footer: some View {
        HStack(spacing: 3) {
            Button(action: studio.inspectSelection) {
                HStack(spacing: 5) {
                    Label("Inspect", systemImage: "info.circle")
                    if studio.preferences.showShortcutLabels { ShortcutBadge(key: keys.label(.inspect)) }
                }
                .padding(.horizontal, 8).frame(height: 26)
                .background(Color.mist, in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain).foregroundStyle(Color.pine)
            .fixedSize().disabled(studio.selectedIndices.isEmpty)
            .help("Select one or more tiles to inspect their coordinates and markings  \(keys.label(.inspect))")
            Color.rule.frame(width: 1, height: 17).padding(.horizontal, 5)
            Image(systemName: studio.hintIsError ? "exclamationmark.triangle" : "cursorarrow")
                .frame(width: 22)
            Text(studio.hint.isEmpty ? prompt : studio.hint)
                .lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                IconButton("minus", "Zoom out  \(keys.label(.zoomOut))") { studio.canvas?.zoom(by: 1/1.2) }
                Button(studio.zoom == 0 ? "<1%" : "\(studio.zoom)%") { studio.canvas?.zoom(by: 100 / (studio.canvas?.scale ?? 100)) }
                    .buttonStyle(.plain).monospacedDigit().frame(width: 47).help("Actual size")
                IconButton("plus", "Zoom in  \(keys.label(.zoomIn))") { studio.canvas?.zoom(by: 1.2) }
                Color.rule.frame(width: 1, height: 17).padding(.horizontal, 6)
                IconButton("viewfinder", "Fit all tiles  \(keys.label(.fit))") { studio.canvas?.fit() }
            }.foregroundStyle(Color.ink)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(studio.hintIsError ? Color.warning : Color.quiet)
        .padding(.horizontal, 13).frame(height: 43)
    }

    private var prompt: String {
        if studio.canvas?.isPasting == true { return "\(studio.preferences.rotationKeys) to rotate  ·  Click to paste  ·  Esc to cancel" }
        switch studio.tool {
        case .erase: return "Click a tile to remove it"
        case .pan: return "Drag to pan  ·  Pinch or scroll to zoom"
        case .select:
            if !studio.selectedIndices.isEmpty {
                return "\(studio.selectedIndices.count) selected  ·  Drag to move  ·  \(studio.preferences.rotationKeys) to rotate  ·  Esc to clear"
            }
            return "Click a tile or drag a box around tile centers  ·  Shift to toggle"
        case .place:
            if studio.selectedIndices.count > 1 {
                return "\(studio.selectedIndices.count) selected  ·  Drag to move  ·  \(studio.preferences.rotationKeys) to rotate  ·  ⇧-click to adjust"
            }
            if studio.selected != nil {
                let flip = studio.canFlip ? "  ·  \(keys.label(.flip)) to flip" : ""
                return "\(studio.preferences.rotationKeys) to rotate\(flip)  ·  ⌘X cut  ·  ⌘C copy  ·  Delete"
            }
            if studio.tiles.isEmpty { return "Click anywhere to place a tile" }
            if let exterior = studio.analysis?.exterior {
                if !exterior.collisions.isEmpty { return "Red hatching marks conflicting tiles and proposed fits" }
                if !exterior.interruptions.isEmpty { return "Dashed lines miss the opposite mark across the open core" }
                return "Place all adds one round of compatible tiles"
            }
            if studio.needsTip(.examples) { return "Try a sample patch from Examples in the sidebar" }
            if studio.family.isPenrose && studio.needsTip(.decapod) { return "Patch → Build decapod grows ten outward worms" }
            if studio.needsTip(.pan) { return "Hold Space and drag or scroll to pan" }
            return "Hover over an edge to see what fits"
        }
    }
}
