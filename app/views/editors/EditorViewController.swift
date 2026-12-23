import AppKit

final class EditorViewController: NSViewController {
    var language: LanguageID = .plainText
    var lineEnding: LineEnding = .lf
    var theme: Theme
    weak var delegate: (any EditorViewControllerDelegate)?

    private let textStorage: NSTextStorage
    private let highlighter: any HighlightProviding

    init(textStorage: NSTextStorage, highlighter: any HighlightProviding, theme: Theme) {
        self.textStorage = textStorage
        self.highlighter = highlighter
        self.theme = theme
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        let layoutManager = EditorLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)

        let textView = EditorTextView(frame: .zero, textContainer: container)
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.autoresizingMask = [.width]
        textView.isRichText = false

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.documentView = textView
        view = scrollView
    }

    func scrollToLine(_ line: Int) {}

    // Menu actions, sent down the responder chain.
    @objc func goToLine(_ sender: Any?) {}
    @objc func toggleWrapLines(_ sender: Any?) {}
    @objc func toggleComment(_ sender: Any?) {}
    @objc func increaseTextSize(_ sender: Any?) {}
    @objc func decreaseTextSize(_ sender: Any?) {}
    @objc func resetTextSize(_ sender: Any?) {}
}
