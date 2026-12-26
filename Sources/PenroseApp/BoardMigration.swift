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
    static func make(_ entries: [Workspace.Migration], file: String?) -> NSAlert {
        let alert = NSAlert()
        let count = entries.reduce(0) { $0 + $1.octagonalRotations + $1.socolarRotations }
        let plural = entries.count > 1
        let name = file.map { "“\($0)”" } ?? "Your previous session"
        alert.messageText = "\(name) was saved before the stability update."
        var message = plural
            ? "Open \(entries.count) unsaved copies in separate tabs? Your original files and earlier session will stay intact."
            : "Open a migrated copy in a new tab? Penrose keeps all saved tiles and markings. Save the copy under a different name or in another folder."
        if count > 0 {
            alert.alertStyle = .warning
            let octagonal = entries.reduce(0) { $0 + $1.octagonalRotations }
            let affected = [(octagonal, "Ammann–Beenker"), (count - octagonal, "Socolar")]
                .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " and ")
            message += "\n\nThe older file omitted markings for \(affected) " + (count == 1 ? "tile." : "tiles.")
            message += " Using saved rotations may change their arrows and lines. The original markings cannot be verified."
        }
        message += file == nil
            ? "\n\nChoose Later to keep working. You can import the earlier session from the File menu."
            : "\n\nCancel leaves this file closed and your current tab unchanged."
        alert.informativeText = message
        let proceed = alert.addButton(withTitle: count > 0 ? "Use Rotations in Copy" : (plural ? "Open Migrated Copies" : "Open Migrated Copy"))
        let cancel = alert.addButton(withTitle: file == nil ? "Later" : "Cancel")
        proceed.keyEquivalent = count > 0 ? "" : "\r"
        cancel.keyEquivalent = count > 0 ? "\r" : "\u{1b}"
        if count > 0 { alert.window.defaultButtonCell = cancel.cell as? NSButtonCell }
        return alert
    }
}
