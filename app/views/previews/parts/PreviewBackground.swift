import AppKit

/// Holds the page, with the find bar above it while that is open.
final class PreviewBackground: NSView {
    var page: NSView? {
        didSet { replace(oldValue, with: page) }
    }

    var findBar: NSView? {
        didSet { replace(oldValue, with: findBar) }
    }

    override var acceptsFirstResponder: Bool { true }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = ThemeService.shared.theme.background.cgColor
    }

    override func layout() {
        super.layout()
        let barHeight = findBar == nil ? 0 : PreviewFindBar.height
        findBar?.frame = NSRect(x: 0, y: bounds.height - barHeight, width: bounds.width, height: barHeight)
        page?.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - barHeight)
    }

    private func replace(_ old: NSView?, with new: NSView?) {
        old?.removeFromSuperview()
        if let new { addSubview(new) }
        needsLayout = true
    }
}
