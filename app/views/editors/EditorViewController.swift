import AppKit

final class EditorViewController: NSViewController, NSTextViewDelegate, NSMenuItemValidation {
    private enum Scroll {
        case centered(line: Int)
        case top(line: Int)
    }

    private static let largeLength = 200_000
    private static let linesLaidOutAfterTarget = 100
    private static let usualTextSize = 13.0
    private static let textSizes = 8.0...48.0

    var language: LanguageID = .plainText {
        didSet {
            textView.language = language
            updateLayoutMode()
            colorizer.reset()
        }
    }
    var lineEnding: LineEnding = .lf {
        didSet { textView.lineEnding = lineEnding }
    }
    var theme: Theme {
        didSet {
            applyStyle()
            colorizer.theme = theme
        }
    }
    weak var delegate: (any EditorViewControllerDelegate)?

    let textView: EditorTextArea
    private let textStorage: NSTextStorage
    private let layoutManager = EditorLayoutManager()
    private let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
    private let scrollView = NSScrollView()
    private let ruler: LineNumberRuler
    private let colorizer: EditorColorizer

    private var attributes: [NSAttributedString.Key: Any] = [:]
    private var textSize = 0.0
    /// Points added to the size in Settings by the text size commands.
    private var textSizeOffset = 0.0
    private var wrapChoice: Bool?
    private var wraps = true
    private var pendingScroll: Scroll?
    private var topLine = 1

    init(textStorage: NSTextStorage, highlighter: any HighlightProviding, theme: Theme) {
        self.textStorage = textStorage
        self.theme = theme
        layoutManager.addTextContainer(container)
        textView = EditorTextArea(storage: textStorage, container: container)
        ruler = LineNumberRuler(textView: textView, layoutManager: layoutManager, scrollView: scrollView, theme: theme)
        colorizer = EditorColorizer(highlighter: highlighter, textView: textView, layoutManager: layoutManager, theme: theme)
        super.init(nibName: nil, bundle: nil)
        identifier = NSUserInterfaceItemIdentifier("editor")

        scrollView.contentView = EditorClip()
        // Outside a scroll view the text view grows upward from its origin.
        scrollView.documentView = textView
        textView.setFrameOrigin(.zero)
        // Styling comes before the layout manager joins, so the first layout is the only one.
        applyStyle()
        container.widthTracksTextView = true
        updateLayoutMode()
        textStorage.addLayoutManager(layoutManager)
        textView.delegate = self
        textView.matchDidChange = { [weak self] in self?.showPosition() }

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
        scrollView.contentView.postsBoundsChangedNotifications = true
        colorizer.reset()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(textWillProcess), name: NSTextStorage.willProcessEditingNotification, object: textStorage)
        center.addObserver(self, selector: #selector(textDidProcess), name: NSTextStorage.didProcessEditingNotification, object: textStorage)
        center.addObserver(self, selector: #selector(didScroll), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        center.addObserver(self, selector: #selector(themeDidChange), name: ThemeService.didChange, object: nil)
        center.addObserver(self, selector: #selector(settingsDidChange), name: UserDefaults.didChangeNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // The document's storage outlives the editor and would keep its layout.
    isolated deinit {
        textStorage.removeLayoutManager(layoutManager)
    }

    override func loadView() {
        view = scrollView
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        if wraps { fitWidth() }
        if let pendingScroll, view.window != nil {
            self.pendingScroll = nil
            scroll(pendingScroll)
        }
        colorizer.check()
    }

    /// Puts the line in the middle of the view.
    func moveCursor(to position: CursorPosition) {
        let line = min(max(1, position.line), textView.lineIndex.lineCount)
        let content = textView.lineIndex.contentRange(ofLine: line, in: textView.text)
        var offset = content.location
        for _ in 1..<max(1, position.column) where offset < content.upperBound {
            offset = textView.text.rangeOfComposedCharacterSequence(at: offset).upperBound
        }
        textView.setSelectedRange(NSRange(location: min(offset, content.upperBound), length: 0))
        scroll(.centered(line: line))
    }

    private var cursorPosition: CursorPosition {
        let cursor = textView.pointedOffset
        let line = textView.lineIndex.line(at: cursor)
        let start = textView.lineIndex.start(ofLine: line)
        let before = NSRange(location: start, length: cursor - start)
        // Counting characters on a line this long would slow every key press.
        let column = before.length > LineIndex.longLineLimit ? before.length : textView.text.substring(with: before).count
        return CursorPosition(line: line, column: column + 1)
    }

    private func scroll(_ target: Scroll) {
        guard view.window != nil, textView.unobscuredRect.height > 0 else {
            pendingScroll = target
            return
        }
        var y: CGFloat
        switch target {
        case .centered(let line):
            y = rowRect(ofLine: line).midY - textView.unobscuredRect.height / 2
        case .top(let line):
            y = line == 1 ? 0 : rowRect(ofLine: line).minY
        }
        let clip = scrollView.contentView
        y -= clip.contentInsets.top
        let origin = NSPoint(x: -clip.contentInsets.left, y: y)
        clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin)
        scrollView.reflectScrolledClipView(clip)
    }

    private func rowRect(ofLine line: Int) -> NSRect {
        let index = textView.lineIndex
        let line = min(line, index.lineCount)
        // The view only grows as text is laid out, so what is around the line has to be laid out before scrolling there.
        let after = index.range(ofLine: min(line + Self.linesLaidOutAfterTarget, index.lineCount))
        textView.scrollRangeToVisible(NSRange(location: after.upperBound, length: 0))
        return textView.firstRowRect(ofLine: line)
    }

    @objc private func didScroll(_ notification: Notification) {
        ruler.needsDisplay = true
        colorizer.check()
        let line = textView.lineIndex.line(at: textView.characterRange(in: textView.unobscuredRect).location)
        guard line != topLine else { return }
        topLine = line
        invalidateRestorableState()
    }

    override func encodeRestorableState(with coder: NSCoder) {
        super.encodeRestorableState(with: coder)
        let selection = textView.selectedRange()
        coder.encode(selection.location, forKey: "editorSelectionStart")
        coder.encode(selection.length, forKey: "editorSelectionLength")
        coder.encode(topLine, forKey: "editorTopLine")
    }

    override func restoreState(with coder: NSCoder) {
        super.restoreState(with: coder)
        guard coder.containsValue(forKey: "editorTopLine") else { return }
        let whole = NSRange(location: 0, length: textView.lineIndex.length)
        let start = min(max(0, coder.decodeInteger(forKey: "editorSelectionStart")), whole.length)
        let length = min(max(0, coder.decodeInteger(forKey: "editorSelectionLength")), whole.length - start)
        textView.setSelectedRange(NSRange(location: start, length: length))
        scroll(.top(line: max(1, coder.decodeInteger(forKey: "editorTopLine"))))
    }

    @objc private func textWillProcess(_ notification: Notification) {
        guard textStorage.editedMask.contains(.editedCharacters) else { return }
        textStorage.addAttributes(attributes, range: textStorage.editedRange)
    }

    // Covers typing, undo and text put in the storage by the document alike.
    @objc private func textDidProcess(_ notification: Notification) {
        guard textStorage.editedMask.contains(.editedCharacters) else { return }
        let new = textStorage.editedRange
        let old = NSRange(location: new.location, length: new.length - textStorage.changeInLength)
        textView.lineIndex.replace(old, withLength: new.length, in: textView.text)
        colorizer.textDidChange(old, replacement: textView.text.substring(with: new))
        ruler.needsDisplay = true
        if needsLayoutModeUpdate || !ruler.fitsLineCount {
            // Resizing anything lays out text, which has to wait until the layout manager knows about the edit.
            Task { [weak self] in
                self?.updateLayoutMode()
                self?.ruler.updateWidth()
            }
        }
    }

    func textDidChange(_ notification: Notification) {
        delegate?.editorTextDidChange(self)
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        invalidateRestorableState()
        showPosition()
    }

    private func showPosition() {
        textView.updateSelectionHighlights()
        ruler.needsDisplay = true
        delegate?.editor(self, didMoveTo: cursorPosition)
    }

    private var hasLongLine: Bool { textView.lineIndex.longLineCount > 0 }

    private var wantsWrap: Bool {
        let setting = UserDefaults.standard.object(forKey: SettingsConstants.wrapLinesKey) as? Bool
        // One long row is laid out again on every key press, while wrapped rows are not.
        return hasLongLine || (wrapChoice ?? setting ?? textView.isProse)
    }

    private var isLarge: Bool { textView.lineIndex.length > Self.largeLength }

    private var needsLayoutModeUpdate: Bool {
        wraps != wantsWrap || colorizer.isEnabled == hasLongLine || layoutManager.allowsNonContiguousLayout != isLarge
    }

    private func updateLayoutMode() {
        layoutManager.allowsNonContiguousLayout = isLarge
        colorizer.isEnabled = !hasLongLine
        guard wraps != wantsWrap else { return }
        wraps = wantsWrap
        let line = topLine
        container.widthTracksTextView = wraps
        textView.isHorizontallyResizable = !wraps
        if wraps { fitWidth() }
        container.size = NSSize(
            width: wraps ? textView.frame.width : CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.sizeToFit()
        scroll(.top(line: line))
    }

    private func fitWidth() {
        let width = textView.unobscuredRect.width
        guard width > 0, textView.frame.width != width else { return }
        textView.setFrameSize(NSSize(width: width, height: textView.frame.height))
    }

    private var settingsTextSize: Double {
        let size = UserDefaults.standard.double(forKey: SettingsConstants.textSizeKey)
        return size > 0 ? size : Self.usualTextSize
    }

    private var wantedTextSize: Double {
        min(max(settingsTextSize + textSizeOffset, Self.textSizes.lowerBound), Self.textSizes.upperBound)
    }

    private func applyStyle() {
        textSize = wantedTextSize
        let font = theme.font(size: textSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = []
        paragraph.defaultTabInterval = " ".size(withAttributes: [.font: font]).width * CGFloat(IndentStyle.tabWidth)
        attributes = [.font: font, .foregroundColor: theme.text, .paragraphStyle: paragraph]

        layoutManager.setLineHeight(for: font)
        textView.defaultParagraphStyle = paragraph
        textView.typingAttributes = attributes
        textView.backgroundColor = theme.background
        textView.currentLineColor = theme.currentLine
        textView.selectedTextAttributes = [.backgroundColor: theme.selection, .foregroundColor: theme.text]
        scrollView.backgroundColor = theme.background
        textStorage.addAttributes(attributes, range: NSRange(location: 0, length: textStorage.length))
        ruler.setAppearance(theme: theme, textSize: textSize)
    }

    private func updateTextSize() {
        guard textSize != wantedTextSize else { return }
        let line = topLine
        applyStyle()
        scroll(.top(line: line))
    }

    @objc private func themeDidChange() {
        theme = ThemeService.shared.theme
    }

    // Arrives on whichever thread changed a default.
    @objc private nonisolated func settingsDidChange(_ notification: Notification) {
        Task { @MainActor [weak self] in
            self?.updateTextSize()
            self?.updateLayoutMode()
        }
    }

    @objc func goToLine(_ sender: Any?) {
        guard let window = view.window else { return }
        let field = NSTextField(string: String(textView.cursorLine))
        field.frame = NSRect(x: 0, y: 0, width: 220, height: 24)
        field.setAccessibilityLabel("Line number")
        let alert = NSAlert()
        alert.messageText = "Go to Line"
        alert.informativeText = "Enter a line from 1 to \(textView.lineIndex.lineCount). Add a column after a colon, like 12:5."
        alert.accessoryView = field
        alert.addButton(withTitle: "Go")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let parts = field.stringValue.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard let first = parts.first, let line = first else { return NSSound.beep() }
            moveCursor(to: CursorPosition(line: line, column: (parts.count > 1 ? parts[1] : nil) ?? 1))
        }
    }

    @objc func toggleWrapLines(_ sender: Any?) {
        wrapChoice = !wraps
        updateLayoutMode()
    }

    @objc func toggleComment(_ sender: Any?) {
        textView.toggleComment()
    }

    @objc func increaseTextSize(_ sender: Any?) {
        textSizeOffset = min(textSize + 1, Self.textSizes.upperBound) - settingsTextSize
        updateTextSize()
    }

    @objc func decreaseTextSize(_ sender: Any?) {
        textSizeOffset = max(textSize - 1, Self.textSizes.lowerBound) - settingsTextSize
        updateTextSize()
    }

    @objc func resetTextSize(_ sender: Any?) {
        textSizeOffset = 0
        updateTextSize()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleWrapLines):
            menuItem.state = wraps ? .on : .off
            return !hasLongLine
        case #selector(toggleComment):
            return CommentStyle(language: language) != nil
        default:
            return true
        }
    }
}
