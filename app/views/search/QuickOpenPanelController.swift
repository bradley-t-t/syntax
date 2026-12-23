import AppKit

@MainActor
final class QuickOpenPanelController: NSObject {
    private let model: FolderModel
    private weak var opener: (any FileOpening)?

    init(model: FolderModel, opener: any FileOpening) {
        self.model = model
        self.opener = opener
    }

    func show(relativeTo window: NSWindow) {}
}
