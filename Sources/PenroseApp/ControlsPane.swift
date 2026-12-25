import SwiftUI

struct ControlsPane: View {
    @ObservedObject var preferences: Preferences
    @State private var query = ""
    @State private var recording: Recording?

    private struct Recording: Identifiable {
        let id: ControlAction
    }

    var body: some View {
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = ControlAction.allCases.filter {
            filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter)
                || $0.group.localizedCaseInsensitiveContains(filter)
                || preferences.controls.label($0).localizedCaseInsensitiveContains(filter)
        }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Find a shortcut", text: $query)
                    .textFieldStyle(.roundedBorder)
                Button("Restore Defaults") { preferences.resetControls() }
                    .disabled(preferences.controls.isDefault)
                    .help("Restore all keyboard shortcuts.")
            }
            Text("Click a shortcut to change it.").foregroundStyle(Color.quiet)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(matches.enumerated()), id: \.element) { index, action in
                        if index == 0 || action.group != matches[index - 1].group {
                            Text(action.group).font(.headline).padding(.vertical, 8)
                        } else {
                            Divider()
                        }
                        HStack {
                            Text(action.title)
                            Spacer()
                            Button { recording = Recording(id: action) } label: {
                                Text(preferences.controls.label(action))
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(preferences.controls.isCustom(action) ? Color.pine : Color.ink)
                                    .frame(minWidth: 54)
                            }
                            .accessibilityLabel("Change shortcut for " + action.title)
                            .accessibilityValue(preferences.controls.label(action))
                        }.padding(.vertical, 4)
                    }
                    if matches.isEmpty {
                        Text("No matching shortcuts").foregroundStyle(Color.quiet).padding()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
            }
            .id(filter)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rule))
            Text("Fixed shortcuts").font(.headline)
            Text("⌘A select all   ·   ⌘X cut   ·   ⌘C copy   ·   ⌘V paste\n⌘Z undo   ·   ⇧⌘Z redo   ·   Delete remove   ·   Esc cancel\nSpace pan   ·   ⌥ free placement   ·   ⌃Tab / ⌃⇧Tab change tabs\n⌘W close tab   ·   ⌘, settings")
                .font(.callout).foregroundStyle(Color.quiet).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20).frame(height: 470)
        .sheet(item: $recording) { choice in
            ShortcutEditor(preferences: preferences, action: choice.id)
        }
    }
}

private struct ShortcutEditor: View {
    @ObservedObject var preferences: Preferences
    let action: ControlAction
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(action.title).font(.headline)
                Spacer()
                ShortcutBadge(key: preferences.controls.label(action))
            }
            Text(action.isMenu
                 ? "Use ⌘, optionally with Shift or Option. Avoid system shortcuts such as Log Out or screenshots."
                 : "Press a new key, with or without Shift.")
                .fixedSize(horizontal: false, vertical: true)
            if let error {
                Text(error).foregroundStyle(Color.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(22).frame(width: 330).foregroundStyle(Color.ink)
        .background(ShortcutCapture(cancel: { dismiss() }) { event in
            error = preferences.rebind(action, event: event)
            if error == nil { dismiss() }
        })
    }
}

// Capture before the menu handles Command shortcuts, only while this sheet has focus.
private struct ShortcutCapture: NSViewRepresentable {
    let cancel: () -> Void
    let receive: (NSEvent) -> Void

    func makeNSView(context: Context) -> Listener { Listener() }
    func updateNSView(_ view: Listener, context: Context) {
        view.cancel = cancel
        view.receive = receive
    }
    static func dismantleNSView(_ view: Listener, coordinator: ()) { view.stop() }

    final class Listener: NSView {
        var cancel: (() -> Void)?
        var receive: ((NSEvent) -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard let window else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(resigned),
                                                    name: NSWindow.didResignKeyNotification, object: window)
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, window.isKeyWindow,
                      event.window === window, !self.isHiddenOrHasHiddenAncestor else { return event }
                if event.keyCode == 53 { self.resigned() }
                else if !event.isARepeat { self.receive?(event) }
                return nil
            }
        }

        @objc private func resigned() {
            stop()
            cancel?()
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        }
    }
}
