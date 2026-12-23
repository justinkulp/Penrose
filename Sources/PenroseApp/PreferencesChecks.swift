#if DEBUG
import Foundation

/// Exercise the on-disk format in memory without reading or writing the user's defaults.
@MainActor func checkPreferences() {
    struct Legacy: Encodable {
        let scrollToCycle = false
        let dots = false
        let style = TileStyle()
        let cheerMode: CheerMode?
    }

    let fresh = Preferences(restore: false)
    precondition(fresh.dockIcon == .automatic && !fresh.cheerEnabled)
    precondition(!fresh.qeRotation && fresh.showTips && fresh.showShortcutLabels)
    fresh.showShortcutLabels = false
    let hidden = Preferences(snapshot: fresh.snapshot)
    precondition(hidden.showTips && !hidden.showShortcutLabels)
    for mode: CheerMode? in [nil, .automatic, .on, .off] {
        let data = try! JSONEncoder().encode(Legacy(cheerMode: mode))
        let prefs = Preferences(snapshot: data)
        precondition(!prefs.scrollToCycle && !prefs.dots)
        precondition(prefs.dockIcon == (mode ?? .automatic) && prefs.cheerEnabled == (mode == .on))
        precondition(!prefs.qeRotation && prefs.showTips && prefs.showShortcutLabels)

        prefs.cheerEnabled.toggle()
        prefs.qeRotation = true
        prefs.showTips = false
        let restored = Preferences(snapshot: prefs.snapshot)
        precondition(restored.dockIcon == (mode ?? .automatic) && restored.cheerEnabled == (mode != .on))
        precondition(restored.qeRotation && !restored.showTips && restored.showShortcutLabels)
        restored.dockIcon = .on
        restored.dockIcon = .off
        precondition(restored.cheerEnabled == prefs.cheerEnabled)
    }
    print("✓ Independent seasonal icon, Cheer skin and keyboard preferences survive migration and reopening")
}
#endif
