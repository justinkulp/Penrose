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
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 740)
        .commands {
            TableCommands(studio: studio)
            #if PENROSE_SPARKLE
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…", action: updates.check).disabled(!updates.canCheck)
            }
            #endif
        }
        Settings {
            PreferencePane(preferences: studio.preferences, updates: updates)
                .preferredColorScheme(.light).tint(.pine)
        }
    }
}

private struct TableCommands: Commands {
    @ObservedObject var studio: Studio
    @FocusedObject private var focusedTable: Studio?
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Tab") { studio.newTab() }.keyboardShortcut("t").disabled(!studio.canChangeTabs)
            if studio.tabCount > 1 && focusedTable === studio {
                Button("Close Tab") { studio.closeTab(studio.activeTabID) }
                    .keyboardShortcut("w").disabled(!studio.canChangeTabs)
            }
            Button("Clear Current Board") { studio.start(nil) }.keyboardShortcut("n")
            Button("Open Boards…") { studio.open() }.keyboardShortcut("o")
            Menu("Open Recent") {
                ForEach(studio.recent, id: \.self) { url in
                    Button(url.lastPathComponent) { studio.openBoard(url) }
                }
                Divider()
                Button("Clear Menu") { studio.clearRecent() }
            }.disabled(studio.recent.isEmpty)
            Button("Browse Folder…") { studio.chooseFolder() }
            Button("Save Boards As…") { studio.save() }.keyboardShortcut("s")
            Button("Revert to Saved") { studio.revertToSaved() }
                .disabled(studio.lastBoard == nil || !studio.canChangeTabs)
            Divider()
            Button("Export PDF…") { studio.export(.pdf) }.disabled(studio.tiles.isEmpty)
                .keyboardShortcut("e", modifiers: [.shift, .command])
            Button("Export SVG…") { studio.export(.svg) }.disabled(studio.tiles.isEmpty)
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
            Button("Rotate Left \(studio.family.degrees)°") { studio.rotate(1) }.keyboardShortcut("[")
            Button("Rotate Right \(studio.family.degrees)°") { studio.rotate(-1) }.keyboardShortcut("]")
            if studio.family.isBoyle {
                // Keep bare F scoped to the canvas, so typing in a text field is safe.
                Button(studio.selected == nil ? "Flip Brush (F)" : "Flip Selected Tile (F)", action: studio.flip)
                    .disabled(!studio.canFlip)
            }
            Button(studio.selectedIndices.count > 1 ? "Remove Selected Tiles" : "Remove Tile") {
                studio.removeSelection()
            }.disabled(studio.selectedIndices.isEmpty)
            Button("Inspect Tile…") { studio.inspection = studio.selected }.disabled(studio.selected == nil)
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
                .keyboardShortcut("[", modifiers: [.shift, .command])
                .disabled(studio.tabCount < 2 || !studio.canChangeTabs)
            Button("Show Next Tab") { studio.cycleTab(1) }
                .keyboardShortcut("]", modifiers: [.shift, .command])
                .disabled(studio.tabCount < 2 || !studio.canChangeTabs)
            Divider()
            Button(studio.showingBoards ? "Show Tile Palette" : "Show Boards") {
                studio.toggleBoards()
            }.keyboardShortcut("b")
            Button("Fit All Tiles") { studio.canvas?.fit() }.keyboardShortcut("0")
            Button("Zoom In") { studio.canvas?.zoom(by: 1.2) }.keyboardShortcut("=")
            Button("Zoom Out") { studio.canvas?.zoom(by: 1/1.2) }.keyboardShortcut("-")
        }
        CommandGroup(replacing: .help) {
            Button("Penrose Help") { studio.helpVisible = true }.keyboardShortcut("/")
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

extension Preferences {
    var leftKey: String { qeRotation ? "Q" : "R" }
    var rightKey: String { qeRotation ? "E" : "⇧R" }
    var rotationKeys: String { "\(leftKey)/\(rightKey)" }

    func shortcut(for tool: Tool) -> String {
        switch tool {
        case .place: return "P"
        case .erase: return qeRotation ? "X" : "E"
        case .pan: return "H"
        }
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
    @ObservedObject var studio: Studio
    @ObservedObject var updates: Updates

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
        .sheet(isPresented: $studio.helpVisible) { Guide(qeRotation: studio.preferences.qeRotation) }
        .sheet(isPresented: Binding(get: { studio.inspection != nil }, set: { if !$0 { studio.inspection = nil } })) {
            if let tile = studio.inspection {
                Inspector(tile: tile, style: studio.preferences.style,
                          redBars: studio.document.redBars, blueBars: studio.document.blueBars,
                          marks: studio.document.marks)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Miniature(tiles: Example.decagon.tiles(.rhombs), angle: 18)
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
            Spacer()
            HStack(spacing: 3) {
                ForEach(Tool.allCases, id: \.self) { tool in
                    let active = studio.tool == tool
                    let key = studio.preferences.shortcut(for: tool)
                    Button { studio.use(tool) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tool.icon)
                            Text(tool.rawValue)
                            if studio.preferences.showShortcutLabels {
                                ShortcutBadge(key: key, active: active)
                            }
                        }
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, studio.preferences.showShortcutLabels ? 8 : 13)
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
            Spacer()
            HStack(spacing: 3) {
                IconButton("sidebar.left", "Boards or tile palette  ⌘B") { studio.toggleBoards() }
                IconButton("folder", "Open boards  ⌘O") { studio.open() }
                IconButton("square.and.arrow.down", "Save boards as JSON  ⌘S") { studio.save() }
                Menu {
                    Button("Export PDF…") { studio.export(.pdf) }
                        .keyboardShortcut("e", modifiers: [.shift, .command])
                    Button("Export SVG…") { studio.export(.svg) }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 31, height: 30).contentShape(Rectangle())
                }.menuStyle(.borderlessButton).menuIndicator(.hidden)
                    .fixedSize().disabled(studio.tiles.isEmpty)
                    .accessibilityLabel("Export figure").help("Export PDF (⇧⌘E) or SVG")
                Color.rule.frame(width: 1, height: 19).padding(.horizontal, 6)
                SettingsLink {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 31, height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Settings  ⌘,").accessibilityLabel("Settings")
                IconButton("questionmark.circle", "Help & shortcuts  ⌘/") { studio.helpVisible = true }
            }.padding(.trailing, 15)
        }.frame(height: 59)
    }

    private var footer: some View {
        HStack(spacing: 3) {
            Image(systemName: studio.hintIsError ? "exclamationmark.triangle" : "cursorarrow")
                .frame(width: 22)
            Text(studio.hint.isEmpty ? prompt : studio.hint)
                .lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                IconButton("minus", "Zoom out  −") { studio.canvas?.zoom(by: 1/1.2) }
                Button(studio.zoom == 0 ? "<1%" : "\(studio.zoom)%") { studio.canvas?.zoom(by: 100 / (studio.canvas?.scale ?? 100)) }
                    .buttonStyle(.plain).monospacedDigit().frame(width: 47).help("Actual size")
                IconButton("plus", "Zoom in  +") { studio.canvas?.zoom(by: 1.2) }
                Color.rule.frame(width: 1, height: 17).padding(.horizontal, 6)
                IconButton("viewfinder", "Fit all tiles  ⇧F") { studio.canvas?.fit() }
            }.foregroundStyle(Color.ink)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(studio.hintIsError ? Color.warning : Color.quiet)
        .padding(.horizontal, 13).frame(height: 43)
    }

    private var prompt: String {
        if studio.canvas?.isPasting == true { return "Q/E to rotate  ·  Click to paste  ·  Esc to cancel" }
        if studio.selectedIndices.count > 1 {
            return "\(studio.selectedIndices.count) tiles  ·  ⇧-click to adjust  ·  ⌘C to copy  ·  Delete to remove"
        }
        if studio.selected != nil {
            let flip = studio.canFlip ? "  ·  F to flip" : ""
            return "\(studio.preferences.rotationKeys) to rotate\(flip)  ·  ⌘C to copy  ·  Delete to remove  ·  I to inspect"
        }
        switch studio.tool {
        case .erase: return "Click a tile to remove it"
        case .pan: return "Drag to pan  ·  Pinch or scroll to zoom"
        case .place:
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
