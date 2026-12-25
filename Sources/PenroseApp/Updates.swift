import SwiftUI
#if PENROSE_SPARKLE
import Sparkle
#endif

/// One controller for the entire app. Sparkle stores its own settings on this Mac.
@MainActor final class Updates: ObservableObject {
    @Published private(set) var canCheck = false

    #if PENROSE_SPARKLE
    private let controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil
    )
    @Published private(set) var automaticChecks = false
    @Published private(set) var automaticInstalls = false

    init() {
        let updater = controller.updater
        updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
        updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$automaticChecks)
        updater.publisher(for: \.automaticallyDownloadsUpdates).assign(to: &$automaticInstalls)
    }

    func check() {
        if canCheck { controller.updater.checkForUpdates() }
    }

    func setAutomaticChecks(_ enabled: Bool) {
        if !enabled { controller.updater.automaticallyDownloadsUpdates = false }
        controller.updater.automaticallyChecksForUpdates = enabled
    }

    func setAutomaticInstalls(_ enabled: Bool) {
        controller.updater.automaticallyDownloadsUpdates = enabled && automaticChecks
    }
    #endif
}

extension Updates {
    static var version: String {
        guard let info = Bundle.main.infoDictionary,
              let version = info["CFBundleShortVersionString"] as? String,
              let build = info["CFBundleVersion"] as? String else { return "Development build" }
        return "Version \(version) (\(build))"
    }

    static var notes: String {
        #if PENROSE_SPARKLE
        guard let file = Bundle.main.url(forResource: "ReleaseNotes", withExtension: "txt") else { return version }
        return (try? String(contentsOf: file, encoding: .utf8)) ?? version
        #else
        return """
        Local preview

        • Expand Statistics for tile counts, holes, exposed edges, defects and area.

        • Choose Patch → Extend Ammann lines to find extra forced moves on Penrose, C4 and F4 boards.

        • On rhomb boards, use Patch → Extend around defects to keep decapods open and see where placements conflict.

        • Tiles keep their angle and face when you drag them. Rotate or flip explicitly to change them.

        • Ammann–Beenker and Socolar tiles keep their lines and arrows when you add a neighbor. Socolar hexagons now turn through all twelve angles.

        • Rotate tiles, selections and paste previews with the same keys. Change shortcuts in Settings → Controls.

        • Select any number of tiles and click Inspect to browse or copy their exact coordinates.

        • Use File → Export Figure to choose PDF or SVG.

        • See your favourite tile and hand placement counts in Settings → Lifetime.

        • The Dock icon changes December 23 through January 2. Choose Appearance for the optional Cheer skin.
        """
        #endif
    }
}

struct WelcomeCard: View {
    @ObservedObject var updates: Updates
    let dismiss: () -> Void
    @State private var showingNotes = false

    var body: some View {
        HStack(spacing: 11) {
            Miniature(tiles: Example.decagon.tiles(.rhombs)).frame(width: 37, height: 37)
            VStack(alignment: .leading, spacing: 4) {
                Text("Welcome to Penrose").font(.system(size: 14, weight: .semibold, design: .rounded))
                Button { showingNotes = true } label: {
                    HStack(spacing: 4) {
                        Text("See Updates")
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(Color.pine).font(.system(size: 12, weight: .medium))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showingNotes) { UpdateDetails(updates: updates) }
            }
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.quiet).frame(width: 22, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Dismiss welcome").accessibilityLabel("Dismiss welcome")
        }
        .padding(.vertical, 12).padding(.leading, 14).padding(.trailing, 8)
        .background(Color.shell, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.rule))
        .shadow(color: Color.ink.opacity(0.12), radius: 9, y: 3)
    }
}

private struct UpdateDetails: View {
    @ObservedObject var updates: Updates
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What’s New in Penrose").font(.title2.bold())
            ScrollView {
                Text(verbatim: Updates.notes).lineSpacing(3).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                #if PENROSE_SPARKLE
                Button("Check for Updates…") {
                    dismiss()
                    updates.check()
                }.disabled(!updates.canCheck)
                #else
                Link(destination: URL(string: "https://github.com/justinkulp/Penrose/releases")!) {
                    Label("View GitHub Releases", systemImage: "arrow.up.right.square")
                }
                #endif
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 435, height: 375)
    }
}

struct UpdatePane: View {
    @ObservedObject var updates: Updates
    @State private var showingNotes = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Penrose").font(.headline)
                    Text(Updates.version).font(.callout).foregroundStyle(Color.quiet)
                }
                Spacer()
                Button("Release Notes") { showingNotes = true }
                    .sheet(isPresented: $showingNotes) { UpdateDetails(updates: updates) }
            }
            Divider()
            #if PENROSE_SPARKLE
            Toggle("Automatically check for updates", isOn: Binding(
                get: { updates.automaticChecks }, set: updates.setAutomaticChecks
            ))
            Toggle("Download and install updates automatically", isOn: Binding(
                get: { updates.automaticInstalls }, set: updates.setAutomaticInstalls
            ))
            .disabled(!updates.automaticChecks)
            HStack {
                Text("Updates come from GitHub.").font(.callout).foregroundStyle(Color.quiet)
                Spacer()
                Button("Check for Updates…", action: updates.check).disabled(!updates.canCheck)
            }
            #else
            Text("This local build uses manual updates. To update, quit Penrose and replace the app with a newer copy.")
                .font(.callout).foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
            #endif
        }
        .padding(24)
    }
}
