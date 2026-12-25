import AppKit
import UniformTypeIdentifiers

extension FigureExporter {
    @MainActor static func savePanel(_ initial: Format) -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = "Export current patch"
        panel.prompt = "Export"
        panel.allowsOtherFileTypes = false
        panel.isExtensionHidden = false
        if #available(macOS 15, *) {
            panel.allowedContentTypes = [.pdf, .svg]
            panel.currentContentType = initial == .pdf ? .pdf : .svg
            panel.showsContentTypes = true
        } else {
            ExportFormatPicker.attach(to: panel, initial: initial)
        }
        panel.nameFieldStringValue = initial == .pdf ? "Penrose.pdf" : "Penrose.svg"
        return panel
    }

    // Encode the type AppKit confirmed, even if the user changed it by typing.
    static func format(for url: URL) -> Format {
        url.pathExtension.lowercased() == "svg" ? .svg : .pdf
    }
}

// Sonoma predates the built-in save-panel format picker. Change the permitted
// type only and let AppKit maintain the user's filename and extension.
private final class ExportFormatPicker: NSPopUpButton {
    weak var panel: NSSavePanel?

    @discardableResult
    static func attach(to panel: NSSavePanel, initial: FigureExporter.Format) -> ExportFormatPicker {
        let picker = ExportFormatPicker(frame: .zero, pullsDown: false)
        picker.panel = panel
        picker.addItems(withTitles: ["PDF", "SVG"])
        picker.selectItem(at: initial == .pdf ? 0 : 1)
        picker.setAccessibilityLabel("Export format")
        picker.target = picker
        picker.action = #selector(ExportFormatPicker.changeFormat)
        picker.changeFormat()
        let row = NSStackView(views: [NSTextField(labelWithString: "Format"), picker])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.edgeInsets = NSEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        row.setFrameSize(row.fittingSize)
        panel.accessoryView = row
        return picker
    }

    @objc func changeFormat() {
        panel?.allowedContentTypes = [indexOfSelectedItem == 0 ? .pdf : .svg]
    }
}

#if DEBUG
@MainActor func checkExportPanel() {
    let panel = FigureExporter.savePanel(.pdf)
    precondition(panel.nameFieldStringValue == "Penrose.pdf" && !panel.allowsOtherFileTypes)
    if #available(macOS 15, *) {
        precondition(panel.showsContentTypes && panel.allowedContentTypes == [.pdf, .svg])
        precondition(panel.currentContentType == .pdf)
        precondition(FigureExporter.savePanel(.svg).currentContentType == .svg)
    }
    let legacy = NSSavePanel()
    let picker = ExportFormatPicker.attach(to: legacy, initial: .svg)
    precondition(legacy.accessoryView != nil && legacy.allowedContentTypes == [.svg])
    picker.selectItem(at: 0)
    picker.changeFormat()
    precondition(legacy.allowedContentTypes == [.pdf])
    precondition(FigureExporter.format(for: URL(fileURLWithPath: "A.1.SVG")) == .svg)
    precondition(FigureExporter.format(for: URL(fileURLWithPath: "A.1.pdf")) == .pdf)
    print("✓ Export formats and confirmed filename selection")
}
#endif
