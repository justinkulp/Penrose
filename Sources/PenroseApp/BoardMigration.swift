import AppKit
import PenroseCore

enum BoardError: LocalizedError {
    case unsupported(Int), original, readback, unrecognized, incompatible(String)

    var errorDescription: String? {
        switch self {
        case .unsupported(let version):
            return "This file uses board format \(version). This copy of Penrose reads formats 1–4. Check for updates to open newer files."
        case .incompatible(let reason):
            return reason + " Save in the current format or export a PDF or SVG to share a view."
        case .unrecognized:
            return "Penrose couldn’t recognize the existing file. Choose another name to keep it intact."
        case .original:
            return "Penrose keeps the earlier file intact. Choose a different name or folder for this copy."
        case .readback:
            return "The saved data would change when reopened. Penrose left the file untouched."
        }
    }
}

@MainActor enum MigrationPrompt {
    // File format identifies an encoding, not a date. Even a brand-new
    // compatible export uses format 3. Only missing marks require a choice.
    static func make(_ entries: [Workspace.Migration?], file: String?) -> NSAlert {
        let alert = NSAlert()
        let octagonal = entries.reduce(0) { $0 + ($1?.octagonalRotations ?? 0) }
        let socolar = entries.reduce(0) { $0 + ($1?.socolarRotations ?? 0) }
        let count = octagonal + socolar
        let plural = entries.count > 1
        var message: String
        if let file {
            alert.messageText = "Some markings are missing in “\(file)”."
            message = "Penrose can use the saved rotations in a separate copy. The original file will stay intact."
        } else {
            alert.messageText = "Import your earlier Penrose session?"
            message = plural
                ? "Open \(entries.count) copies in separate tabs? Your files and earlier session will stay intact."
                : "Open a copy in a new tab? Your files and earlier session will stay intact."
        }
        if count > 0 {
            alert.alertStyle = .warning
            let affected = [(octagonal, "Ammann–Beenker"), (socolar, "Socolar")]
                .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " and ")
            message += "\n\nThe original markings cannot be verified for \(affected) " + (count == 1 ? "tile." : "tiles.")
            message += " Using saved rotations may change their arrows and lines."
        }
        if file == nil {
            message += "\n\nIf you choose Later, use File → Import Earlier Session… to return to it."
        }
        alert.informativeText = message
        let proceed = alert.addButton(withTitle: count > 0 ? "Use Rotations in Copy" : (plural ? "Import Tabs" : "Import Tab"))
        let cancel = alert.addButton(withTitle: file == nil ? "Later" : "Cancel")
        proceed.keyEquivalent = count > 0 ? "" : "\r"
        cancel.keyEquivalent = count > 0 ? "\r" : "\u{1b}"
        if count > 0 { alert.window.defaultButtonCell = cancel.cell as? NSButtonCell }
        return alert
    }
}
