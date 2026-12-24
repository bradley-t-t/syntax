import AppKit
import SwiftUI

/// Shown with `showWindow(_:)`.
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    /// In the order of the toolbar.
    enum Pane: Int {
        case general, appearance, assistant, defaultEditor
    }

    private let panes = NSTabViewController()

    init() {
        panes.tabStyle = .toolbar
        panes.addTabViewItem(Self.pane("General", symbol: "gearshape", GeneralSettingsView()))
        panes.addTabViewItem(Self.pane("Appearance", symbol: "paintpalette", AppearanceSettingsView()))
        panes.addTabViewItem(Self.pane("Assistant", symbol: "sparkles", AssistantSettingsView()))
        panes.addTabViewItem(Self.pane("Default Editor", symbol: "doc.text", DefaultEditorSettingsView()))

        let window = NSWindow(contentViewController: panes)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isRestorable = false
        window.center()
        super.init(window: window)
        window.delegate = self
        windowFrameAutosaveName = "Settings"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ pane: Pane) {
        showWindow(nil)
        panes.selectedTabViewItemIndex = pane.rawValue
    }

    private static func pane(_ title: String, symbol: String, _ view: some View) -> NSTabViewItem {
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = .preferredContentSize
        controller.title = title
        let item = NSTabViewItem(viewController: controller)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }
}

extension SettingsWindowController: NSWindowDelegate {
    func windowDidBecomeKey(_ notification: Notification) {
        DefaultEditorService.shared.refresh()
    }

    /// Closing a window does not make its views disappear, so the pane cannot stop the questions itself.
    func windowWillClose(_ notification: Notification) {
        DefaultEditorService.shared.stop()
    }
}
