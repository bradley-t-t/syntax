import Foundation

@MainActor
protocol FileOpening: AnyObject {
    func openFile(at url: URL, asPreview: Bool)
    func openFile(at url: URL, movingTo position: CursorPosition)
    func openFileInNewWindow(at url: URL)
    func openFolder(at url: URL)
    func openUntitled(containing text: String)
}
