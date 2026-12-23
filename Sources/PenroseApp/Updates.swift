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

struct UpdatePane: View {
    @ObservedObject var updates: Updates
    @State private var showingNotes = false

    private var version: String {
        guard let info = Bundle.main.infoDictionary,
              let version = info["CFBundleShortVersionString"] as? String,
              let build = info["CFBundleVersion"] as? String else { return "Development build" }
        return "Version \(version) (\(build))"
    }

    private var notes: String? {
        guard let file = Bundle.main.url(forResource: "ReleaseNotes", withExtension: "txt") else { return nil }
        return try? String(contentsOf: file, encoding: .utf8)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Penrose").font(.headline)
                    Text(version).font(.callout).foregroundStyle(Color.quiet)
                }
                Spacer()
                if let notes {
                    Button("Release Notes") { showingNotes = true }
                        .sheet(isPresented: $showingNotes) {
                            VStack(alignment: .leading, spacing: 16) {
                                Text("Release Notes").font(.title2.bold())
                                ScrollView {
                                    Text(verbatim: notes).lineSpacing(3).textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                HStack {
                                    Spacer()
                                    Button("Done") { showingNotes = false }
                                        .keyboardShortcut(.defaultAction)
                                }
                            }
                            .padding(24).frame(width: 400, height: 320)
                        }
                }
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
