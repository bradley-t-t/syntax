import AppKit

/// Holds the page, with the format bar above it while it is edited, and the find bar while that is open.
final class PreviewBackground: NSView {
    var page: NSView? {
        didSet { replace(oldValue, with: page) }
    }

    var findBar: NSView? {
        didSet { replace(oldValue, with: findBar) }
    }

    var formatBar: NSView? {
        didSet { replace(oldValue, with: formatBar) }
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
        let formatHeight = formatBar == nil ? 0 : PageFormatBar.height
        formatBar?.frame = NSRect(x: 0, y: bounds.height - barHeight - formatHeight, width: bounds.width, height: formatHeight)
        page?.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - barHeight - formatHeight)
    }

    private func replace(_ old: NSView?, with new: NSView?) {
        old?.removeFromSuperview()
        if let new { addSubview(new) }
        needsLayout = true
    }
}
