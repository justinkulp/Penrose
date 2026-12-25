#if DEBUG
import AppKit

/// Exercise the on-disk format in memory without reading or writing the user's defaults.
@MainActor func checkPreferences() {
    struct Legacy: Encodable {
        let qeRotation = true // Obsolete v1 flag must not re-enable Q/E.
        let scrollToCycle = false
        let dots = false
        let style = TileStyle()
        let cheerMode: CheerMode?
    }

    let fresh = Preferences(restore: false)
    precondition(fresh.dockIcon == .automatic && !fresh.cheerEnabled)
    precondition(fresh.controls.isDefault && fresh.showTips && fresh.showShortcutLabels)
    fresh.showShortcutLabels = false
    let hidden = Preferences(snapshot: fresh.snapshot)
    precondition(hidden.showTips && !hidden.showShortcutLabels)
    for mode: CheerMode? in [nil, .automatic, .on, .off] {
        let data = try! JSONEncoder().encode(Legacy(cheerMode: mode))
        let prefs = Preferences(snapshot: data)
        precondition(!prefs.scrollToCycle && !prefs.dots)
        precondition(prefs.dockIcon == (mode ?? .automatic) && prefs.cheerEnabled == (mode == .on))
        precondition(prefs.controls.isDefault && prefs.leftKey == "R" && prefs.shortcut(for: .erase) == "E" && prefs.showTips && prefs.showShortcutLabels)

        prefs.cheerEnabled.toggle()
        prefs.controls = Controls(overrides: ["rotateLeft": "l", "export": "⇧⌘e"])
        prefs.showTips = false
        let restored = Preferences(snapshot: prefs.snapshot)
        precondition(restored.dockIcon == (mode ?? .automatic) && restored.cheerEnabled == (mode != .on))
        precondition(restored.leftKey == "L" && restored.controls.label(.export) == "⇧⌘E" && !restored.showTips && restored.showShortcutLabels)
        restored.dockIcon = .on
        restored.dockIcon = .off
        precondition(restored.cheerEnabled == prefs.cheerEnabled)
    }
    func event(_ text: String, _ flags: NSEvent.ModifierFlags = [], _ code: UInt16 = 0) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                         windowNumber: 0, context: nil, characters: text, charactersIgnoringModifiers: text,
                         isARepeat: false, keyCode: code)!
    }
    let actions = ControlAction.allCases
    let keys = fresh.controls
    precondition(Set(actions.map(keys.key)).count == actions.count)
    precondition(keys.label(.export) == "⌘P" && !actions.contains { keys.label($0) == "⌘N" })
    precondition(keys.canvasAction(for: event("q")) == nil && keys.canvasAction(for: event("e")) == .erase)
    precondition(keys.canvasAction(for: event("R", [.option, .shift])) == .rotateRight)
    precondition(keys.canvasAction(for: event("\t", .shift, 48)) == .previousFit)
    precondition(keys.canvasAction(for: event("?", .shift)) == .help)
    precondition(keys.canvasAction(for: event("+", .shift)) == .zoomIn)
    precondition(keys.canvasAction(for: event("s", .control)) == nil)
    precondition(fresh.rebind(.inspect, event: event("r")) != nil)
    precondition(fresh.rebind(.inspect, event: event("i", .command)) != nil)
    precondition(fresh.rebind(.export, event: event("v", .command)) != nil)
    precondition(fresh.rebind(.export, event: event("q", .command)) != nil)
    precondition(fresh.rebind(.export, event: event("Q", [.shift, .command])) != nil)
    precondition(fresh.rebind(.export, event: event("Q", [.option, .shift, .command])) != nil)
    precondition(fresh.rebind(.export, event: event("V", [.option, .shift, .command])) != nil)
    for digit in 3...6 {
        precondition(Controls(overrides: ["export": "⇧⌘\(digit)"]).isDefault)
    }
    precondition(fresh.rebind(.export, event: event("g", .command)) != nil)
    precondition(fresh.controls.isDefault)
    precondition(fresh.rebind(.inspect, event: event("J", .shift)) == nil)
    precondition(fresh.controls.canvasAction(for: event("i")) == nil)
    precondition(fresh.controls.canvasAction(for: event("J", .shift)) == .inspect)
    precondition(fresh.rebind(.export, event: event("E", [.command, .shift])) == nil)
    let reloaded = Preferences(snapshot: fresh.snapshot)
    precondition(reloaded.controls.label(.inspect) == "⇧J" && reloaded.controls.label(.export) == "⇧⌘E")
    reloaded.resetControls()
    precondition(reloaded.controls.isDefault && !reloaded.showShortcutLabels)
    precondition(Controls(overrides: ["inspect": "r"]).isDefault)
    print("✓ Shortcut conflicts, held modifiers, rebinding, persistence and reset")
    print("✓ Independent seasonal icon, Cheer skin and keyboard preferences survive migration and reopening")
}
#endif
