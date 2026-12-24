import AppKit
import SwiftUI

/// The left panel: the files of the folder, or the outline of the open file.
final class NavigatorViewController: NSViewController {
    private static let pauseBeforeOutline = Duration.milliseconds(250)

    let model = NavigatorModel()
    var onSelectItem: ((OutlineItem) -> Void)?

    private weak var opener: (any FileOpening)?
    private let picker = NSSegmentedControl(labels: ["Files", "Outline"], trackingMode: .selectOne, target: nil, action: nil)
    private var folder: FolderModel?
    private var files: SidebarViewController?
    private var shown: NSViewController?
    private var language = LanguageID.plainText
    private var reading: Task<Void, Never>?

    /// Nil until the user picks one. Until then the panel shows whichever has more to offer.
    var chosenMode: NavigatorModel.Mode? {
        didSet { showContent() }
    }

    private var mode: NavigatorModel.Mode {
        chosenMode ?? (folder == nil && model.hasFile && OutlineUtility.hasOutline(language) ? .outline : .files)
    }

    init(opener: any FileOpening) {
        self.opener = opener
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    isolated deinit {
        reading?.cancel()
    }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 400))
        picker.target = self
        picker.action = #selector(pick)
        picker.segmentDistribution = .fillEqually
        picker.setAccessibilityLabel("Left Panel")
        picker.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(picker)
        NSLayoutConstraint.activate([
            picker.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            picker.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            picker.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
        ])
        showContent()
    }

    // MARK: Files

    func show(folder: FolderModel?) {
        self.folder = folder
        files = folder.flatMap { folder in opener.map { SidebarViewController(model: folder, opener: $0) } }
        shown = nil
        showContent()
    }

    func selectFile(at url: URL?) {
        files?.selectFile(at: url)
        model.enclosingFolder = url?.deletingLastPathComponent()
    }

    var place: SidebarViewController.Place? {
        get { files?.isViewLoaded == true ? files?.place : nil }
        set { if let newValue, files?.isViewLoaded == true { files?.place = newValue } }
    }

    // MARK: Outline

    /// Reads the outline again, once the text has been left alone for a moment.
    func showOutline(of document: TextDocument?) {
        reading?.cancel()
        model.hasFile = document != nil
        guard let document else {
            language = .plainText
            model.outline = []
            return showContent()
        }
        if language != document.language {
            language = document.language
            model.outline = []
        }
        showContent()
        let text = document.textStorage.string
        let (language, isFirst) = (language, model.outline.isEmpty)
        reading = Task { [weak self] in
            if !isFirst { try? await Task.sleep(for: Self.pauseBeforeOutline) }
            guard !Task.isCancelled else { return }
            let items = await Self.items(in: text, language)
            guard !Task.isCancelled, let self else { return }
            if model.outline != items { model.outline = items }
        }
    }

    @concurrent
    private static func items(in text: String, _ language: LanguageID) async -> [OutlineItem] {
        OutlineUtility.items(in: text, language: language)
    }

    // MARK: Contents

    @objc private func pick() {
        chosenMode = NavigatorModel.Mode(rawValue: picker.selectedSegment)
        view.window?.invalidateRestorableState()
    }

    private func showContent() {
        guard isViewLoaded else { return }
        picker.selectedSegment = mode.rawValue
        switch mode {
        case .files: if let files { show(files) } else if !(shown is NSHostingController<OpenFileList>) { show(openFileList()) }
        case .outline: if !(shown is NSHostingController<OutlineList>) { show(outlineList()) }
        }
    }

    private func outlineList() -> NSViewController {
        NSHostingController(rootView: OutlineList(model: model) { [weak self] in self?.onSelectItem?($0) })
    }

    private func openFileList() -> NSViewController {
        NSHostingController(rootView: OpenFileList(
            model: model,
            select: { id in SyntaxDocumentController.current?.editorWindows.first { ObjectIdentifier($0) == id }?.showWindow(nil) },
            showFolder: { [weak self] in (self?.view.window?.windowController as? EditorWindowController)?.showFolder(at: $0) },
            chooseFolder: { SyntaxDocumentController.current?.openFolder(nil) }
        ))
    }

    private func show(_ controller: NSViewController) {
        guard controller.parent !== self || controller.view.superview !== view else { return }
        for child in children {
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
        shown = controller
        addChild(controller)
        // The width belongs to the user, not to the longest row.
        (controller as? NSHostingController<OutlineList>)?.sizingOptions = []
        (controller as? NSHostingController<OpenFileList>)?.sizingOptions = []
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.topAnchor.constraint(equalTo: picker.bottomAnchor, constant: 6),
            controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }
}
