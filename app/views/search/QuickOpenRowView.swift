import AppKit

/// Keeps the selected row in the accent color while the keyboard is in the search field.
final class QuickOpenRowView: NSTableRowView {
    override var isEmphasized: Bool {
        get { true }
        set {}
    }
}
