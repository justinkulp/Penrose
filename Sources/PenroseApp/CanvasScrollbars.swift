import AppKit

/// Native scrollbars for a y-up tabletop with no fixed document frame.
@MainActor final class CanvasScrollbars: NSObject {
    static let thickness = NSScroller.scrollerWidth(for: .small, scrollerStyle: .legacy)

    // AppKit infers each axis from the aspect ratio at initialization.
    private let horizontal = NSScroller(frame: CGRect(x: 0, y: 0, width: 100, height: 12))
    private let vertical = NSScroller(frame: CGRect(x: 0, y: 0, width: 12, height: 100))
    private let onPan: (CGPoint) -> Void
    private var x = Axis()
    private var y = Axis()
    private var scrolling = false

    init(in view: NSView, onPan: @escaping (CGPoint) -> Void) {
        self.onPan = onPan
        super.init()
        for bar in [horizontal, vertical] {
            bar.scrollerStyle = .legacy
            bar.controlSize = .small
            bar.appearance = NSAppearance(named: .aqua)
            bar.target = self
            bar.action = #selector(scroll(_:))
            bar.isEnabled = true
            bar.isContinuous = true
            bar.isHidden = true
            view.addSubview(bar)
        }
        horizontal.setAccessibilityLabel("Pan board horizontally")
        vertical.setAccessibilityLabel("Pan board vertically")
    }

    func contains(_ point: CGPoint) -> Bool {
        !horizontal.isHidden && (horizontal.frame.contains(point) || vertical.frame.contains(point))
    }

    func update(bounds: CGRect, content: CGRect) {
        let w = Self.thickness
        let hide = content.isNull || min(bounds.width, bounds.height) < 4 * w
        horizontal.isHidden = hide
        vertical.isHidden = hide
        guard !hide else { return }

        horizontal.frame = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width - w, height: w)
        vertical.frame = CGRect(x: bounds.maxX - w, y: bounds.minY + w, width: w, height: bounds.height - w)
        x.update(horizontal, viewport: bounds.width, extent: content.width,
                 offset: bounds.midX - content.midX, scrolling: scrolling)
        // The vertical scroller counts down from the top, while the view counts up.
        y.update(vertical, viewport: bounds.height, extent: content.height,
                 offset: content.midY - bounds.midY, scrolling: scrolling)
    }

    @objc private func scroll(_ sender: NSScroller) {
        scrolling = true
        defer { scrolling = false }
        if sender === horizontal {
            onPan(CGPoint(x: -x.delta(sender), y: 0))
        } else {
            onPan(CGPoint(x: 0, y: y.delta(sender)))
        }
    }

    private struct Axis {
        var viewport: CGFloat = 0
        var span: CGFloat = 0
        var offset: CGFloat = 0

        @MainActor mutating func update(_ bar: NSScroller, viewport: CGFloat, extent: CGFloat,
                                        offset: CGFloat, scrolling: Bool) {
            self.viewport = viewport
            self.offset = offset
            // Leave room to center either edge, even for a tiny patch. Free pan
            // can travel farther. Keep the range stable while dragging back.
            if !scrolling { span = max(viewport, extent, 2 * abs(offset)) }
            bar.knobProportion = viewport / (viewport + span)
            bar.doubleValue = 0.5 + offset / span
        }

        @MainActor func delta(_ bar: NSScroller) -> CGFloat {
            switch bar.hitPart {
            case .decrementPage: return max(-0.9 * viewport, -span / 2 - offset)
            case .incrementPage: return min(0.9 * viewport, span / 2 - offset)
            default: return (bar.doubleValue - 0.5) * span - offset
            }
        }
    }
}
