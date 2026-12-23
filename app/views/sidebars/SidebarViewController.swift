import AppKit

final class SidebarViewController: NSViewController {
    private let model: FolderModel
    private weak var opener: (any FileOpening)?

    init(model: FolderModel, opener: any FileOpening) {
        self.model = model
        self.opener = opener
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        view = NSView()
    }

    /// Selects and reveals the open file; nil clears the selection.
    func selectFile(at url: URL?) {}
}
