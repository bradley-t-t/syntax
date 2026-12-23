import AppKit

/// Brings back a folder window with no file open. Windows with a document are restored by the document controller.
final class FolderWindowRestoration: NSObject, NSWindowRestoration {
    static func restoreWindow(
        withIdentifier identifier: NSUserInterfaceItemIdentifier, state: NSCoder,
        completionHandler: @escaping (NSWindow?, (any Error)?) -> Void
    ) {
        guard let controller = SyntaxDocumentController.current, let url = EditorWindowController.folderURL(in: state) else {
            completionHandler(nil, CocoaError(.fileNoSuchFile))
            return
        }
        completionHandler(controller.addWindow(folder: controller.folderModel(for: url), beside: nil).window, nil)
    }
}
