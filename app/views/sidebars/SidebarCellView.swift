import AppKit

/// One row of the sidebar: a symbol and a name. The folder's own name is the heading, without a symbol.
final class SidebarCellView: NSTableCellView {
    init(identifier: NSUserInterfaceItemIdentifier, isHeading: Bool) {
        super.init(frame: .zero)
        self.identifier = identifier
        let label = NSTextField(labelWithString: "")
        label.lineBreakMode = .byTruncatingMiddle
        label.allowsExpansionToolTips = true
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        textField = label
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
        ])
        if isHeading {
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2).isActive = true
            return
        }
        let symbol = NSImageView()
        symbol.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        symbol.translatesAutoresizingMaskIntoConstraints = false
        symbol.cell?.setAccessibilityElement(false)
        addSubview(symbol)
        imageView = symbol
        NSLayoutConstraint.activate([
            symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
            symbol.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            symbol.widthAnchor.constraint(equalToConstant: 20),
            label.leadingAnchor.constraint(equalTo: symbol.trailingAnchor, constant: 5),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(_ node: FolderNode) {
        textField?.stringValue = node.name
        textField?.textColor = node.contents == .unreadable || node.isLoop ? .secondaryLabelColor : .labelColor
        let symbol = if node.contents == .unreadable {
            FileSymbol.unreadableFolder
        } else if node.isFolder {
            FileSymbol.folder
        } else {
            FileSymbol.name(forFileNamed: node.name)
        }
        imageView?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        imageView?.contentTintColor = node.isFolder && !node.isLoop && node.contents != .unreadable ? .controlAccentColor : .secondaryLabelColor
        let note: String? = if node.contents == .unreadable {
            "You don’t have permission to open this folder."
        } else if node.isLoop {
            "This link leads back to a folder above it."
        } else {
            nil
        }
        toolTip = note
        let kind = node.isFolder ? "folder" : "file"
        textField?.cell?.setAccessibilityLabel([node.name, kind, note].compactMap(\.self).joined(separator: ", "))
    }
}
