import AppKit

final class EditorTextArea: NSTextView {
    var lineIndex: LineIndex
    var language: LanguageID = .plainText {
        didSet { writingToolsBehavior = isProse ? .default : .none }
    }
    var lineEnding: LineEnding = .lf
    var currentLineColor: NSColor = .clear
    /// Called before each drawing.
    var willDraw: (() -> Void)?
    var matchDidChange: (() -> Void)?

    private let storage: NSTextStorage
    private var brackets: [NSRange] = []
    private var isFindReplacing = false
    /// The last range scrolled to while the find bar is open: its match, which it selects only as it closes.
    /// Others scroll to ranges too, so it is shown and never selected.
    private var match: NSRange? {
        didSet { if match != oldValue { matchDidChange?() } }
    }

    /// The live text. Reading `string` would copy all of it.
    var text: NSString { storage.mutableString }

    var isProse: Bool { language == .markdown || language == .plainText }

    var cursorLine: Int { lineIndex.line(at: selectedRange().location) }

    /// The place the status bar and the line numbers point out: the match on show in the find bar, or the cursor.
    var pointedOffset: Int { min((match ?? selectedRange()).location, lineIndex.length) }

    init(storage: NSTextStorage, container: NSTextContainer) {
        self.storage = storage
        lineIndex = LineIndex(text: storage.mutableString)
        super.init(frame: .zero, textContainer: container)

        allowsUndo = true
        isRichText = false
        importsGraphics = false
        usesFindBar = true
        isIncrementalSearchingEnabled = true
        usesFontPanel = false
        usesRuler = false

        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticTextCompletionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        smartInsertDeleteEnabled = false
        inlinePredictionType = .no
        mathExpressionCompletionType = .no
        allowedWritingToolsResultOptions = .plainText

        textContainerInset = NSSize(width: 0, height: 10)
        container.lineFragmentPadding = 8
        isVerticallyResizable = true
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        autoresizingMask = [.width]
        setAccessibilityLabel("File contents")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The part of the view that no ruler, find bar or toolbar covers.
    var unobscuredRect: NSRect {
        guard let clip = enclosingScrollView?.contentView else { return visibleRect }
        let insets = clip.contentInsets
        let bounds = clip.bounds
        return NSRect(
            x: bounds.minX + insets.left,
            y: bounds.minY + insets.top,
            width: max(0, bounds.width - insets.left - insets.right),
            height: max(0, bounds.height - insets.top - insets.bottom)
        )
    }

    /// The characters laid out in `rect`, which is in this view's coordinates.
    func characterRange(in rect: NSRect) -> NSRange {
        guard let layoutManager, let textContainer else { return NSRange(location: 0, length: 0) }
        let origin = textContainerOrigin
        let glyphs = layoutManager.glyphRange(forBoundingRect: rect.offsetBy(dx: -origin.x, dy: -origin.y), in: textContainer)
        return layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
    }

    // Rewrapping to a new width scrolls the cursor into view, which would push the space above line 1 out of sight.
    override func setFrameSize(_ size: NSSize) {
        let wasAtTop = unobscuredRect.minY <= 0
        super.setFrameSize(size)
        guard wasAtTop, unobscuredRect.minY > 0, let scrollView = enclosingScrollView else { return }
        let clip = scrollView.contentView
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: -clip.contentInsets.top))
        scrollView.reflectScrolledClipView(clip)
    }

    override func scrollRangeToVisible(_ range: NSRange) {
        super.scrollRangeToVisible(range)
        if range.length > 0, enclosingScrollView?.isFindBarVisible == true { match = range }
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        match = nil
    }

    /// The first row of a line, as wide as the view.
    func firstRowRect(ofLine line: Int) -> NSRect {
        rowRect(at: lineIndex.start(ofLine: line))
    }

    private func rowRect(at offset: Int) -> NSRect {
        guard let layoutManager else { return .zero }
        var rect: NSRect
        if offset < lineIndex.length {
            rect = layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: offset), effectiveRange: nil)
        } else {
            layoutManager.ensureLayout(forCharacterRange: NSRange(location: max(0, offset - 1), length: min(1, offset)))
            rect = layoutManager.extraLineFragmentRect
        }
        rect.origin.x = 0
        rect.origin.y += textContainerOrigin.y
        rect.size.width = bounds.width
        return rect
    }

    /// The rows of the cursor's line within `visible`, or nothing while text is selected or the line is elsewhere.
    func currentLineRect(visible: NSRange) -> NSRect? {
        guard selectedRange().length == 0, match == nil else { return nil }
        let line = lineIndex.range(ofLine: cursorLine)
        guard line.location <= visible.upperBound, line.upperBound >= visible.location else { return nil }
        let first = rowRect(at: max(line.location, visible.location))
        guard line.length > 0 else { return first }
        return first.union(rowRect(at: min(line.upperBound - 1, visible.upperBound)))
    }

    override func viewWillDraw() {
        super.viewWillDraw()
        willDraw?()
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        let visible = characterRange(in: rect)
        if let line = currentLineRect(visible: visible), line.intersects(rect) {
            currentLineColor.setFill()
            line.fill()
        }
        guard let layoutManager, let textContainer else { return }
        NSColor.systemFill.setFill()
        for bracket in brackets where NSLocationInRange(bracket.location, visible) {
            let glyphs = layoutManager.glyphRange(forCharacterRange: bracket, actualCharacterRange: nil)
            let box = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
                .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
            NSBezierPath(roundedRect: box.insetBy(dx: -0.5, dy: 2), xRadius: 3, yRadius: 3).fill()
        }
    }

    func updateSelectionHighlights() {
        let selection = selectedRange()
        brackets = selection.length == 0 ? BracketUtility.pair(around: selection.location, in: text) : []
        setNeedsDisplay(visibleRect)
    }

    override func insertText(_ string: Any, replacementRange: NSRange) {
        guard let plain = (string as? NSAttributedString)?.string ?? string as? String else { return }
        super.insertText(LineEndingUtility.convert(plain, to: lineEnding), replacementRange: replacementRange)
    }

    override func insertNewline(_ sender: Any?) {
        let selection = selectedRange()
        let line = lineIndex.contentRange(ofLine: lineIndex.line(at: selection.location), in: text)
        let indent = min(LineEditUtility.indentLength(of: line, in: text), selection.location - line.location)
        let inserted = lineEnding.rawValue + text.substring(with: NSRange(location: line.location, length: indent))
        replace(selection, with: inserted)
    }

    override func insertLineBreak(_ sender: Any?) { insertNewline(sender) }
    override func insertParagraphSeparator(_ sender: Any?) { insertNewline(sender) }
    override func insertNewlineIgnoringFieldEditor(_ sender: Any?) { insertNewline(sender) }

    override func insertTab(_ sender: Any?) {
        let style = IndentStyle.detect(in: text, language: language)
        let selection = selectedRange()
        if selection.length > 0 {
            apply(LineEditUtility.indent(selectedLines(), in: text, style: style))
        } else if style.usesTabs {
            replace(selection, with: style.unit)
        } else {
            let start = lineIndex.start(ofLine: lineIndex.line(at: selection.location))
            var column = 0
            for offset in start..<selection.location {
                column += text.character(at: offset) == 0x09 ? IndentStyle.tabWidth - column % IndentStyle.tabWidth : 1
            }
            replace(selection, with: String(repeating: " ", count: style.width - column % style.width))
        }
    }

    override func insertTabIgnoringFieldEditor(_ sender: Any?) { insertTab(sender) }

    override func insertBacktab(_ sender: Any?) {
        apply(LineEditUtility.outdent(selectedLines(), in: text, style: IndentStyle.detect(in: text, language: language)))
    }

    func toggleComment() {
        guard let style = CommentStyle(language: language) else { return }
        apply(LineEditUtility.toggleComment(selectedLines(), in: text, style: style))
    }

    /// The window opens files dragged in. They come here first, because Finder sends their names along as text.
    private func opener(of drag: any NSDraggingInfo) -> (any NSDraggingDestination)? {
        drag.draggedFiles.isEmpty ? nil : window?.delegate as? any NSDraggingDestination
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        opener(of: sender)?.draggingEntered?(sender) ?? super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        opener(of: sender)?.draggingEntered?(sender) ?? super.draggingUpdated(sender)
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        opener(of: sender) != nil || super.prepareForDragOperation(sender)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        opener(of: sender)?.performDragOperation?(sender) ?? super.performDragOperation(sender)
    }

    override func concludeDragOperation(_ sender: (any NSDraggingInfo)?) {
        if let sender, opener(of: sender) != nil { return }
        super.concludeDragOperation(sender)
    }

    // Drags are matched by the old name for text.
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [.string, NSPasteboard.PasteboardType("NSStringPboardType")]
    }

    override func readSelection(from pasteboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard let pasted = pasteboard.string(forType: .string) else { return false }
        replace(rangeForUserTextChange, with: LineEndingUtility.convert(pasted, to: lineEnding))
        return true
    }

    /// The selected lines without their endings. A line the selection only touches the start of is left out.
    private func selectedLines() -> [NSRange] {
        let selection = selectedRange()
        var lines = lineIndex.lines(in: selection)
        if lines.count > 1, lineIndex.start(ofLine: lines.upperBound) == selection.upperBound {
            lines = lines.lowerBound...(lines.upperBound - 1)
        }
        return lines.map { lineIndex.contentRange(ofLine: $0, in: text) }
    }

    // The find bar asks here before it replaces text, and then calls replaceCharacters. Both convert, so undo records what really goes in.
    @objc(shouldReplaceCharactersInRanges:withStrings:)
    func shouldReplaceCharacters(inRanges ranges: [NSValue], with strings: [String]) -> Bool {
        isFindReplacing = shouldChangeText(inRanges: ranges, replacementStrings: strings.map { LineEndingUtility.convert($0, to: lineEnding) })
        return isFindReplacing
    }

    override func replaceCharacters(in range: NSRange, with string: String) {
        super.replaceCharacters(in: range, with: isFindReplacing ? LineEndingUtility.convert(string, to: lineEnding) : string)
    }

    override func didChangeText() {
        isFindReplacing = false
        match = nil
        super.didChangeText()
    }

    private func apply(_ replacements: [TextReplacement]) {
        guard let first = replacements.first, let last = replacements.last else { return }
        let selection = selectedRange()
        var pieces = ""
        var end = first.range.location
        for replacement in replacements {
            pieces += text.substring(with: NSRange(location: end, length: replacement.range.location - end))
            pieces += replacement.text
            end = replacement.range.upperBound
        }
        let isCursor = selection.length == 0
        let start = moved(selection.location, by: replacements, staysBefore: !isCursor)
        let finish = isCursor ? start : moved(selection.upperBound, by: replacements, staysBefore: false)
        replace(
            NSRange(location: first.range.location, length: last.range.upperBound - first.range.location),
            with: pieces,
            selecting: NSRange(location: start, length: finish - start)
        )
    }

    private func moved(_ offset: Int, by replacements: [TextReplacement], staysBefore: Bool) -> Int {
        var shift = 0
        for replacement in replacements {
            let range = replacement.range
            if range.location > offset { break }
            if range.length == 0, range.location == offset, staysBefore || replacement.keepsCursorBefore { break }
            if range.upperBound > offset { return range.location + shift }
            shift += replacement.delta
        }
        return offset + shift
    }

    /// One undo step. Without `selecting` the cursor ends up after the new text.
    private func replace(_ range: NSRange, with string: String, selecting selection: NSRange? = nil) {
        breakUndoCoalescing()
        guard shouldChangeText(in: range, replacementString: string) else { return }
        storage.replaceCharacters(in: range, with: string)
        didChangeText()
        let selection = selection ?? NSRange(location: range.location + string.utf16.count, length: 0)
        setSelectedRange(selection)
        breakUndoCoalescing()
        scrollRangeToVisible(selection)
    }

    // The system's own versions lay out or walk the text from the top, which stalls on a large file.
    private var isLarge: Bool { layoutManager?.allowsNonContiguousLayout == true }

    override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

    override func accessibilityInsertionPointLineNumber() -> Int {
        isLarge ? cursorLine - 1 : super.accessibilityInsertionPointLineNumber()
    }

    override func accessibilityLine(for index: Int) -> Int {
        isLarge ? lineIndex.line(at: index) - 1 : super.accessibilityLine(for: index)
    }

    override func accessibilityRange(forLine line: Int) -> NSRange {
        guard isLarge else { return super.accessibilityRange(forLine: line) }
        guard (0..<lineIndex.lineCount).contains(line) else { return NSRange(location: NSNotFound, length: 0) }
        return lineIndex.range(ofLine: line + 1)
    }
}
