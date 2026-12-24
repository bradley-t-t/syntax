import AppKit
import Observation

final class StatusBar: NSView {
    private static let height: CGFloat = 26
    private static let lineEndings: [LineEnding] = [.lf, .crlf]

    private let model: StatusBarModel
    private let position = NSTextField(labelWithString: "")
    private let encoding = NSTextField(labelWithString: "UTF-8 with BOM")
    private let language = StatusBarPopUpButton()
    private let lineEnding = StatusBarPopUpButton()
    private var changes: Task<Void, Never>?

    init(model: StatusBarModel) {
        self.model = model
        super.init(frame: .zero)
        addControls()
        showTheme()
        NotificationCenter.default.addObserver(self, selector: #selector(showTheme), name: ThemeService.didChange, object: nil)
        changes = Task { [weak self] in
            let values = Observations { (model.position.line, model.position.column, model.language, model.lineEnding, model.hasBOM) }
            for await _ in values {
                guard let self else { return }
                showModel()
            }
        }
        showModel()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        changes?.cancel()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: Self.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        ThemeService.shared.theme.background.setFill()
        bounds.fill()
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill(using: .sourceOver)
    }

    @objc private func showTheme() {
        let color = ThemeService.shared.theme.gutterText
        for label in [position, encoding] { label.textColor = color }
        for button in [language, lineEnding] { button.contentTintColor = color }
        needsDisplay = true
    }

    private func addControls() {
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Status Bar")

        let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        for label in [position, encoding] {
            label.font = font
        }
        encoding.toolTip = "The file starts with a byte order mark."

        addItems([.plainText], to: language)
        language.menu?.addItem(.separator())
        addItems(
            LanguageID.allCases.filter { $0 != .plainText }
                .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending },
            to: language
        )
        language.action = #selector(selectLanguage)

        for ending in Self.lineEndings {
            lineEnding.addItem(withTitle: ending == .lf ? "LF" : "CRLF")
        }
        lineEnding.action = #selector(selectLineEnding)

        // VoiceOver reads a control through its cell.
        position.cell?.setAccessibilityLabel("Cursor Position")
        encoding.cell?.setAccessibilityLabel("Text Encoding")
        for (button, name) in [(language, "Language"), (lineEnding, "Line Ending")] {
            button.cell?.setAccessibilityLabel(name)
            button.toolTip = name
            button.target = self
            button.isBordered = false
            button.controlSize = .small
            button.font = font
        }

        let bar = NSStackView()
        bar.setViews([position], in: .leading)
        bar.setViews([encoding, language, lineEnding], in: .trailing)
        bar.spacing = 12
        bar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bar)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            bar.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
        ])
    }

    private func addItems(_ languages: [LanguageID], to button: NSPopUpButton) {
        for language in languages {
            button.addItem(withTitle: language.displayName)
            button.lastItem?.representedObject = language
        }
    }

    private func showModel() {
        position.stringValue = "Line \(model.position.line), Column \(model.position.column)"
        encoding.isHidden = !model.hasBOM
        language.selectItem(withTitle: model.language.displayName)
        lineEnding.selectItem(at: Self.lineEndings.firstIndex(of: model.lineEnding) ?? 0)
        language.invalidateIntrinsicContentSize()
        lineEnding.invalidateIntrinsicContentSize()
    }

    /// The button shows the model's value again until its owner accepts the choice.
    @objc private func selectLanguage() {
        guard let chosen = language.selectedItem?.representedObject as? LanguageID else { return }
        showModel()
        model.onSelectLanguage?(chosen)
    }

    @objc private func selectLineEnding() {
        let chosen = Self.lineEndings[lineEnding.indexOfSelectedItem]
        showModel()
        model.onSelectLineEnding?(chosen)
    }
}
