import AppKit

/// A file's symbol, its name, and its folder in gray, with the matched letters in bold.
final class QuickOpenCellView: NSTableCellView {
    private let symbol = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let folder = NSTextField(labelWithString: "")
    private var item: QuickOpenItem?

    override init(frame: NSRect) {
        super.init(frame: frame)
        symbol.symbolConfiguration = .init(pointSize: 14, weight: .regular)
        symbol.cell?.setAccessibilityElement(false)
        name.lineBreakMode = .byTruncatingMiddle
        folder.lineBreakMode = .byTruncatingHead
        name.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        folder.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        name.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        folder.cell?.setAccessibilityElement(false)
        for part in [symbol, name, folder] {
            part.translatesAutoresizingMaskIntoConstraints = false
            addSubview(part)
        }
        NSLayoutConstraint.activate([
            symbol.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            symbol.widthAnchor.constraint(equalToConstant: 22),
            symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
            name.leadingAnchor.constraint(equalTo: symbol.trailingAnchor, constant: 6),
            name.centerYAnchor.constraint(equalTo: centerYAnchor),
            folder.leadingAnchor.constraint(equalTo: name.trailingAnchor, constant: 8),
            folder.firstBaselineAnchor.constraint(equalTo: name.firstBaselineAnchor),
            folder.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -4),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { draw() }
    }

    func show(_ item: QuickOpenItem) {
        self.item = item
        symbol.image = NSImage(systemSymbolName: FileSymbol.name(forFileNamed: item.name), accessibilityDescription: nil)
        name.cell?.setAccessibilityLabel(item.label)
        draw()
    }

    private func draw() {
        guard let item else { return }
        let isSelected = backgroundStyle == .emphasized
        let strong: NSColor = isSelected ? .alternateSelectedControlTextColor : .labelColor
        let quiet: NSColor = isSelected ? .alternateSelectedControlTextColor.withAlphaComponent(0.8) : .secondaryLabelColor
        symbol.contentTintColor = quiet
        name.attributedStringValue = Self.marked(item.name, item.nameOffsets, size: 13, color: strong, markColor: strong)
        folder.attributedStringValue = Self.marked(item.folder, item.folderOffsets, size: 12, color: quiet, markColor: strong)
    }

    private static func marked(_ text: String, _ offsets: [Int], size: CGFloat, color: NSColor, markColor: NSColor) -> NSAttributedString {
        let result = NSMutableAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: color])
        for offset in offsets {
            let letter = (text as NSString).rangeOfComposedCharacterSequence(at: offset)
            result.addAttributes([.font: NSFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: markColor], range: letter)
        }
        return result
    }
}
