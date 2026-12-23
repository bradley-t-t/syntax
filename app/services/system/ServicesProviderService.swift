import AppKit

/// The method names match the NSMessage values in Info.plist.
@MainActor
final class ServicesProviderService: NSObject {
    private weak var opener: (any FileOpening)?

    init(opener: any FileOpening) {
        self.opener = opener
    }

    @objc func openSelection(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let text = pasteboard.string(forType: .string), !text.isEmpty else {
            error.pointee = "The selection has no text."
            return
        }
        NSApp.activate()
        opener?.openUntitled(containing: text)
    }

    @objc func openFiles(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let found = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        guard let urls = found as? [URL], !urls.isEmpty else {
            error.pointee = "The selection has no files or folders."
            return
        }
        NSApp.activate()
        for url in urls {
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                opener?.openFolder(at: url)
            } else {
                opener?.openFile(at: url, asPreview: false)
            }
        }
    }
}
