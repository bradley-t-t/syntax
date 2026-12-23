import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // The first document controller created becomes the shared one.
        _ = SyntaxDocumentController()
        NSApp.mainMenu = MainMenu.make()
    }
}
