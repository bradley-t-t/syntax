import AppKit

final class LineNumberRulerView: NSRulerView {
    private let textView: EditorTextView
    private let layoutManager: EditorLayoutManager
    private var font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    private var theme: Theme

    override var isOpaque: Bool { true }

    init(textView: EditorTextView, layoutManager: EditorLayoutManager, scrollView: NSScrollView, theme: Theme) {
        self.textView = textView
        self.layoutManager = layoutManager
        self.theme = theme
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        reservedThicknessForMarkers = 0
        reservedThicknessForAccessoryView = 0
        clipsToBounds = true
        // Hidden, but still an element: the scroll view throws when its ruler is not one.
        setAccessibilityHidden(true)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func setAppearance(theme: Theme, textSize: CGFloat) {
        self.theme = theme
        font = .monospacedDigitSystemFont(ofSize: max(9, textSize - 2), weight: .regular)
        updateWidth()
    }

    /// Room for three digits, more once the file has them.
    private var wantedWidth: CGFloat {
        let digits = max(3, String(textView.lineIndex.lineCount).count)
        return (CGFloat(digits) * "0".size(withAttributes: [.font: font]).width + 24).rounded(.up)
    }

    var fitsLineCount: Bool { ruleThickness == wantedWidth }

    func updateWidth() {
        if !fitsLineCount { ruleThickness = wantedWidth }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        theme.background.setFill()
        dirtyRect.fill()
        drawHashMarksAndLabels(in: dirtyRect)
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        let index = textView.lineIndex
        let shown = textView.characterRange(in: textView.visibleRect)
        let offset = convert(NSPoint.zero, from: textView).y

        if let current = textView.currentLineRect(visible: shown) {
            theme.currentLine.setFill()
            NSRect(x: 0, y: current.minY + offset, width: bounds.width, height: current.height).fill()
        }

        let pointedLine = index.line(at: textView.pointedOffset)
        for line in index.lines(in: shown) {
            let row = textView.firstRowRect(ofLine: line)
            let label = String(line) as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: line == pointedLine ? theme.text : theme.gutterText,
            ]
            let width = label.size(withAttributes: attributes).width
            let top = row.minY + offset + layoutManager.baseline - font.ascender.rounded(.up)
            label.draw(at: NSPoint(x: bounds.width - 12 - width, y: top), withAttributes: attributes)
        }
    }
}
