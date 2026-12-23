import AppKit

/// The method names match the NSMessage values in Info.plist.
@MainActor
final class ServicesProviderService: NSObject {
    private weak var opener: (any FileOpening)?

    init(opener: any FileOpening) {
        self.opener = opener
    }

    @objc func openSelection(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {}

    @objc func openFiles(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {}
}
