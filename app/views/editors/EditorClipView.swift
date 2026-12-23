import AppKit

/// The find bar lies over the top of the text. The text moves along with it, so the first line on show stays the first.
final class EditorClipView: NSClipView {
    override var contentInsets: NSEdgeInsets {
        get { super.contentInsets }
        set {
            let top = bounds.minY + super.contentInsets.top
            let hasMoved = newValue.top != super.contentInsets.top
            super.contentInsets = newValue
            guard hasMoved else { return }
            scroll(to: NSPoint(x: bounds.minX, y: top - newValue.top))
            enclosingScrollView?.reflectScrolledClipView(self)
        }
    }
}
