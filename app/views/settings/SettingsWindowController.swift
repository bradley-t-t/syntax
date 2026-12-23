import AppKit

/// Shown with `showWindow(_:)`.
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    init() {
        super.init(window: NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
