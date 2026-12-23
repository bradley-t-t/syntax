import AppKit

final class EditorWindowController: NSWindowController {
    init(document: TextDocument?, folder: FolderModel?) {
        let window = NSWindow(contentViewController: MainSplitViewController(document: document, folder: folder))
        window.title = "Syntax"
        window.setContentSize(NSSize(width: 960, height: 640))
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
