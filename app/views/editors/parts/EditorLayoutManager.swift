import AppKit

/// Gives every line the same height, whatever fonts its characters fall back to, with the text centered in it.
final class EditorLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
    private(set) var lineHeight: CGFloat = 0
    private(set) var baseline: CGFloat = 0

    override init() {
        super.init()
        delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func setLineHeight(for font: NSFont) {
        lineHeight = (font.pointSize * 1.5).rounded()
        baseline = ((lineHeight + font.ascender + font.descender) / 2).rounded()
    }

    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>,
        baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer,
        forGlyphRange glyphRange: NSRange
    ) -> Bool {
        lineFragmentRect.pointee.size.height = lineHeight
        lineFragmentUsedRect.pointee.size.height = lineHeight
        baselineOffset.pointee = baseline
        return true
    }

    // The empty line after a final line ending does not go through the delegate.
    override func setExtraLineFragmentRect(_ fragmentRect: NSRect, usedRect: NSRect, textContainer container: NSTextContainer) {
        var fragmentRect = fragmentRect
        var usedRect = usedRect
        fragmentRect.size.height = lineHeight
        usedRect.size.height = lineHeight
        super.setExtraLineFragmentRect(fragmentRect, usedRect: usedRect, textContainer: container)
    }
}
