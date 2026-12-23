import AppKit

/// The editor above the status bar, a formatted page, or a hint when no file is open.
final class DocumentPaneViewController: NSViewController {
    private let statusBar: StatusBarView
    private let hintLabel = NSTextField(labelWithString: "")
    private var content: NSViewController?

    /// Shown while no file is open.
    var hint = "" {
        didSet { hintLabel.stringValue = hint }
    }

    init(status: StatusBarModel) {
        statusBar = StatusBarView(model: status)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func loadView() {
        view = NSView()
        view.clipsToBounds = true
        statusBar.translatesAutoresizingMaskIntoConstraints = false
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusBar)
        view.addSubview(hintLabel)
        // Weaker than the window's own size, so a long status line never keeps the window from narrowing.
        let trailing = statusBar.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        trailing.priority = .windowSizeStayPut - 1
        NSLayoutConstraint.activate([
            statusBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            trailing,
            statusBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            hintLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hintLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            hintLabel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40)
        ])
        show(nil)
    }

    func show(_ newContent: NSViewController?, hasStatusBar: Bool = false) {
        loadViewIfNeeded()
        content?.view.removeFromSuperview()
        content?.removeFromParent()
        content = newContent
        statusBar.isHidden = !hasStatusBar
        hintLabel.isHidden = newContent != nil
        guard let newContent else { return }
        addChild(newContent)
        newContent.view.translatesAutoresizingMaskIntoConstraints = false
        // A scroll view with both scroll bars paints past its bottom edge.
        newContent.view.clipsToBounds = true
        view.addSubview(newContent.view)
        NSLayoutConstraint.activate([
            // Below the title bar and the tab bar.
            newContent.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            newContent.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            newContent.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            newContent.view.bottomAnchor.constraint(equalTo: hasStatusBar ? statusBar.topAnchor : view.bottomAnchor)
        ])
    }
}
