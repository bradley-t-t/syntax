import AppKit

final class TextDocument: NSDocument {
    let textStorage = NSTextStorage()

    override func makeWindowControllers() {
        addWindowController(EditorWindowController(document: self, folder: nil))
    }

    nonisolated override func read(from data: Data, ofType typeName: String) throws {
        let contents = try FileContents(data: data)
        MainActor.assumeIsolated {
            textStorage.setAttributedString(NSAttributedString(string: contents.text))
        }
    }

    nonisolated override func data(ofType typeName: String) throws -> Data {
        throw CocoaError(.featureUnsupported)
    }
}
