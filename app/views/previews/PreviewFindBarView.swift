import AppKit

@MainActor
protocol PreviewFindBarViewDelegate: AnyObject {
    func findBarDidChangeText(_ findBar: PreviewFindBarView)
    func findBar(_ findBar: PreviewFindBarView, findBackwards: Bool)
    func findBarDidClose(_ findBar: PreviewFindBarView)
}

/// Asks for the text to find on a page.
final class PreviewFindBarView: NSView, NSSearchFieldDelegate {
    static let height = 32.0

    weak var delegate: (any PreviewFindBarViewDelegate)?
    private let field = PreviewFindField()
    private let message = NSTextField(labelWithString: "Not found")

    var text: String {
        get { field.stringValue }
        set { field.stringValue = newValue }
    }

    var showsNotFound = false {
        didSet { message.isHidden = !showsNotFound }
    }

    init() {
        super.init(frame: .zero)
        field.placeholderString = "Find"
        field.controlSize = .small
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        field.sendsSearchStringImmediately = true
        field.target = self
        field.action = #selector(textDidChange)
        field.delegate = self
        message.font = field.font
        message.textColor = .secondaryLabelColor
        message.isHidden = true

        let steps = NSSegmentedControl(
            images: [
                NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Find Previous") ?? NSImage(),
                NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Find Next") ?? NSImage(),
            ],
            trackingMode: .momentary, target: self, action: #selector(step)
        )
        steps.controlSize = .small
        steps.setToolTip("Find Previous", forSegment: 0)
        steps.setToolTip("Find Next", forSegment: 1)
        let done = NSButton(title: "Done", target: self, action: #selector(close))
        done.controlSize = .small

        let stack = NSStackView(views: [field, message, steps, done])
        stack.translatesAutoresizingMaskIntoConstraints = false
        field.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func focus() {
        field.selectText(nil)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(insertNewline(_:)):
            delegate?.findBar(self, findBackwards: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
        case #selector(cancelOperation(_:)):
            close()
        default:
            return false
        }
        return true
    }

    @objc private func textDidChange() {
        delegate?.findBarDidChangeText(self)
    }

    @objc private func step(_ sender: NSSegmentedControl) {
        delegate?.findBar(self, findBackwards: sender.selectedSegment == 0)
    }

    @objc private func close() {
        delegate?.findBarDidClose(self)
    }
}

private final class PreviewFindField: NSSearchField {
    override class var cellClass: AnyClass? {
        get { PreviewFindFieldCell.self }
        set {}
    }
}

private final class PreviewFindFieldCell: NSSearchFieldCell {
    private let editor = PreviewFindFieldEditor()

    override func fieldEditor(for controlView: NSView) -> NSTextView? {
        editor.isFieldEditor = true
        return editor
    }
}

/// Leaves the Find commands to the page while the keyboard is in the find bar.
private final class PreviewFindFieldEditor: NSTextView {
    override func responds(to selector: Selector!) -> Bool {
        selector != #selector(performTextFinderAction(_:)) && super.responds(to: selector)
    }
}
