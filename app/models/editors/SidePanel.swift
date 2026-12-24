import AppKit

/// One panel beside the editor.
@MainActor
final class SidePanel {
    let item: NSSplitViewItem
    let minimum: CGFloat
    let usualWidth: CGFloat
    /// The window is too narrow for the panel, which comes back when there is room.
    var madeWay = false
    /// Set until the view has a size, because a divider cannot move before.
    var pendingWidth: CGFloat?

    init(item: NSSplitViewItem, minimum: CGFloat, maximum: CGFloat, usualWidth: CGFloat, shownKey: String) {
        self.item = item
        self.minimum = minimum
        self.usualWidth = usualWidth
        pendingWidth = usualWidth
        item.minimumThickness = minimum
        item.maximumThickness = maximum
        item.canCollapse = true
        item.canCollapseFromWindowResize = false
        // Hiding or showing a panel leaves the window's width alone.
        item.collapseBehavior = .preferResizingSiblingsWithFixedSplitView
        item.isCollapsed = !(UserDefaults.standard.object(forKey: shownKey) as? Bool ?? true)
    }

    var isShown: Bool { !item.isCollapsed }

    /// Shown, or only hidden for want of room.
    var isWanted: Bool { isShown || madeWay }

    var width: CGFloat { pendingWidth ?? item.viewController.view.frame.width }

    func set(width: CGFloat, isHidden: Bool) {
        if width > 0 { pendingWidth = width }
        item.isCollapsed = isHidden
        madeWay = false
    }
}
