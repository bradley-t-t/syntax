import AppKit

final class MarkdownPreviewViewController: NSViewController {
    override func loadView() {
        view = NSView()
    }

    func update(markdown: String, baseURL: URL?) {}

    func scrollToLine(_ line: Int) {}
}
