import AppKit

final class PreviewBackgroundView: NSView {
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Theme.standard.background.cgColor
    }
}
