@MainActor
protocol EditorViewControllerDelegate: AnyObject {
    func editorTextDidChange(_ editor: EditorViewController)
    func editor(_ editor: EditorViewController, didMoveTo position: CursorPosition)
    func editor(_ editor: EditorViewController, didScrollToLine line: Int)
}
