import AppKit

/// As wide as the chosen title, where a plain pop-up button is as wide as its longest item.
final class StatusBarPopUpButton: NSPopUpButton {
    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        let title = (titleOfSelectedItem ?? "") as NSString
        size.width = ceil(title.size(withAttributes: [.font: font as Any]).width) + 24
        return size
    }
}
