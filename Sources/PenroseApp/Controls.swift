import SwiftUI

/// Stable identifiers persist across releases. Declaration order sets the
/// order in Settings. Commands belong to menus, single keys to the canvas.
enum ControlAction: String, CaseIterable {
    case place, select, erase, pan, rotateLeft, rotateRight, flip, nextFit, previousFit
    case tile1, tile2, tile3, tile4, tile5
    case lines, marks, inspect, forced, inflate
    case fit, zoomIn, zoomOut, help
    case newTab, open, save, export, boards, previousTab, nextTab
    case menuRotateLeft, menuRotateRight, menuFit, menuZoomIn, menuZoomOut, menuHelp

    static let tileKeys: [Self] = [.tile1, .tile2, .tile3, .tile4, .tile5]

    private var spec: (group: String, title: String, key: String) {
        switch self {
        case .place: ("Tools", "Place", "p")
        case .select: ("Tools", "Select", "s")
        case .erase: ("Tools", "Erase", "e")
        case .pan: ("Tools", "Pan", "h")
        case .rotateLeft: ("Tools", "Rotate left", "r")
        case .rotateRight: ("Tools", "Rotate right", "⇧r")
        case .flip: ("Tools", "Flip tile", "f")
        case .nextFit: ("Tools", "Next fit", "\t")
        case .previousFit: ("Tools", "Previous fit", "⇧\t")
        case .tile1: ("Tile palette", "Tile 1", "1")
        case .tile2: ("Tile palette", "Tile 2", "2")
        case .tile3: ("Tile palette", "Tile 3", "3")
        case .tile4: ("Tile palette", "Tile 4", "4")
        case .tile5: ("Tile palette", "Tile 5", "5")
        case .lines: ("Analysis", "Ammann lines", "a")
        case .marks: ("Analysis", "Matching marks", "m")
        case .inspect: ("Analysis", "Inspect selection", "i")
        case .forced: ("Analysis", "Forced moves and dead ends", "⌘g")
        case .inflate: ("Analysis", "Inflate", "⇧⌘i")
        case .fit: ("View", "Fit all tiles", "⇧f")
        case .zoomIn: ("View", "Zoom in", "=")
        case .zoomOut: ("View", "Zoom out", "-")
        case .help: ("View", "Help", "/")
        case .newTab: ("Files and tabs", "New tab", "⌘t")
        case .open: ("Files and tabs", "Open boards", "⌘o")
        case .save: ("Files and tabs", "Save boards as", "⌘s")
        case .export: ("Files and tabs", "Export figure", "⌘p")
        case .boards: ("Files and tabs", "Show or hide boards", "⌘b")
        case .previousTab: ("Files and tabs", "Previous tab", "⇧⌘[")
        case .nextTab: ("Files and tabs", "Next tab", "⇧⌘]")
        case .menuRotateLeft: ("Menu alternatives", "Rotate left", "⌘[")
        case .menuRotateRight: ("Menu alternatives", "Rotate right", "⌘]")
        case .menuFit: ("Menu alternatives", "Fit all tiles", "⌘0")
        case .menuZoomIn: ("Menu alternatives", "Zoom in", "⌘=")
        case .menuZoomOut: ("Menu alternatives", "Zoom out", "⌘-")
        case .menuHelp: ("Menu alternatives", "Help", "⌘/")
        }
    }

    var title: String { spec.title }
    var group: String { spec.group }
    var isMenu: Bool { spec.key.contains("⌘") }
    var defaultKey: String { spec.key }
}

struct Controls {
    private(set) var overrides: [String: String] = [:]
    private static let reserved: Set<String> = [
        "⌘a", "⌘c", "⌘x", "⌘v", "⌘z", "⇧⌘z", "⌘w", "⌘q", "⌘m", "⌘h", "⌥⌘h",
        "⌥⌘m", "⌥⌘w", "⌥⌘q", "⌥⌘d", "⇧⌘/", "⇧⌘w", "⌥⇧⌘v",
        "⇧⌘q", "⌥⇧⌘q", "⇧⌘3", "⇧⌘4", "⇧⌘5", "⇧⌘6"
    ]

    init(overrides: [String: String] = [:]) {
        // Restore all keys together so swaps survive relaunch. Ignore stale
        // action names and reject ambiguous maps from older versions.
        for action in ControlAction.allCases {
            if let key = overrides[action.rawValue], Self.allowed(key, for: action), key != action.defaultKey {
                self.overrides[action.rawValue] = key
            }
        }
        if Set(ControlAction.allCases.map(key)).count != ControlAction.allCases.count { self.overrides = [:] }
    }

    var isDefault: Bool { overrides.isEmpty }
    func isCustom(_ action: ControlAction) -> Bool { overrides[action.rawValue] != nil }
    func key(_ action: ControlAction) -> String { overrides[action.rawValue] ?? action.defaultKey }
    func label(_ action: ControlAction) -> String {
        key(action).uppercased().replacingOccurrences(of: "\t", with: "Tab")
    }

    private static func allowed(_ key: String, for action: ControlAction) -> Bool {
        guard let last = key.last, !reserved.contains(key) else { return false }
        let prefix = String(key.dropLast())
        if last == "\t" { return !action.isMenu && (prefix == "" || prefix == "⇧") }
        guard "abcdefghijklmnopqrstuvwxyz0123456789[]=-/".contains(last) else { return false }
        if action.isMenu { return ["⌘", "⇧⌘", "⌥⌘", "⌥⇧⌘"].contains(prefix) }
        return prefix == "" || (prefix == "⇧" && last != "/" && last != "=")
    }

    /// AppKit's charactersIgnoringModifiers still includes Shift. Use the
    /// current keyboard layout for shifted punctuation, including ⌘⇧[ and ].
    private static func chord(_ event: NSEvent, canvas: Bool = false) -> String? {
        let flags = event.modifierFlags
        guard !flags.contains(.control) else { return nil }
        var key = event.keyCode == 48 ? "\t" : event.charactersIgnoringModifiers?.lowercased() ?? ""
        var shift = flags.contains(.shift)
        if !flags.contains(.command), key == "+" || key == "?" {
            key = key == "+" ? "=" : "/"
            shift = false
        } else if shift && key != "\t" && key.first?.isLetter != true {
            key = event.characters(byApplyingModifiers: [])?.lowercased() ?? key
        }
        guard key.count == 1 else { return nil }
        return (!canvas && flags.contains(.option) ? "⌥" : "") + (shift ? "⇧" : "") +
            (flags.contains(.command) ? "⌘" : "") + key
    }

    mutating func assign(_ action: ControlAction, event: NSEvent) -> String? {
        guard let candidate = Self.chord(event), Self.allowed(candidate, for: action) else {
            return action.isMenu
                ? "Use ⌘ with a letter, number or [ ] = − /. Avoid reserved Mac shortcuts."
                : "Use a letter, number, Tab or [ ] = − /, optionally with Shift."
        }
        if let other = ControlAction.allCases.first(where: { $0 != action && key($0) == candidate }) {
            return "\(label(other)) is already assigned to \(other.title)."
        }
        overrides[action.rawValue] = candidate == action.defaultKey ? nil : candidate
        return nil
    }

    func canvasAction(for event: NSEvent) -> ControlAction? {
        guard !event.modifierFlags.contains(.command), let pressed = Self.chord(event, canvas: true),
              let action = ControlAction.allCases.first(where: { key($0) == pressed }) else { return nil }
        // Option is a held gesture during free placement, never a tool switch.
        if event.modifierFlags.contains(.option),
           ![.rotateLeft, .rotateRight, .flip, .nextFit, .previousFit].contains(action) { return nil }
        return action
    }

    func menu(_ action: ControlAction) -> KeyboardShortcut {
        let shortcut = key(action)
        var modifiers: EventModifiers = .command
        if shortcut.contains("⇧") { modifiers.insert(.shift) }
        if shortcut.contains("⌥") { modifiers.insert(.option) }
        return KeyboardShortcut(KeyEquivalent(shortcut.last!), modifiers: modifiers)
    }
}

extension Preferences {
    func rebind(_ action: ControlAction, event: NSEvent) -> String? {
        var changed = controls
        if let error = changed.assign(action, event: event) { return error }
        controls = changed
        return nil
    }

    func resetControls() { controls = Controls() }
    var leftKey: String { controls.label(.rotateLeft) }
    var rightKey: String { controls.label(.rotateRight) }
    var rotationKeys: String { "\(leftKey)/\(rightKey)" }

    func shortcut(for tool: Tool) -> String {
        switch tool {
        case .place: controls.label(.place)
        case .select: controls.label(.select)
        case .erase: controls.label(.erase)
        case .pan: controls.label(.pan)
        }
    }
}
