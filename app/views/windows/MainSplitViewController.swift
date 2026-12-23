import AppKit

final class MainSplitViewController: NSSplitViewController {
    init(document: TextDocument?, folder: FolderModel?) {
        super.init(nibName: nil, bundle: nil)
        let editor = EditorViewController(
            textStorage: document?.textStorage ?? NSTextStorage(),
            highlighter: TreeSitterHighlighter(),
            theme: .standard
        )
        addSplitViewItem(NSSplitViewItem(viewController: editor))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
