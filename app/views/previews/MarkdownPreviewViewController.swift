import AppKit
import SwiftUI
import WebKit

final class MarkdownPreviewViewController: NSViewController, WKNavigationDelegate, NSMenuItemValidation, PreviewFindBarDelegate {
    /// Text longer than this takes seconds to lay out as a page.
    static let byteLimit = 50_000_000
    private static let placeKey = "pageTopLine"
    /// The text size at which the page has its natural size.
    private static let standardTextSize = 13.0
    private static let textSizes = 8.0...48.0

    private let renderer = MarkdownRenderService()
    private let place = PreviewPlaceService()
    private let background = PreviewBackground()
    private let findBar = PreviewFindBar()
    private let notice = NSTextField(labelWithString: "This page could not be shown.")
    private var webView: PreviewWebPage?
    private var pageState = PageState.none
    private var baseURL: URL?
    private var html: String?
    /// What the page showed when its process last died.
    private var fatalHTML: String?
    /// The line to go to once the page has loaded.
    private var waitingLine: Double?
    private var refresh: Task<Void, Never>?
    /// Points added to the size in Settings by the text size commands.
    private var textSizeOffset = 0.0
    private var hasFindMark = false

    private let edits = PageEditService()
    let bar = PageFormatModel()
    private(set) var isEditing = false
    /// Whether the page itself has changed over to the editor.
    private var isEditorOpen = false
    /// The text the page was last given or last gave, with plain line endings.
    private var markdown = ""
    var onEditingChange: (() -> Void)?
    /// Called with the whole text after each edit.
    var onEdit: ((String) -> Void)?

    private enum PageState {
        case none, requested, loading, ready
    }

    override func loadView() {
        view = background
        notice.textColor = ThemeService.shared.theme.gutterText
        notice.isHidden = true
        notice.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(notice)
        NSLayoutConstraint.activate([
            notice.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            notice.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        findBar.delegate = self
        edits.onText = { [weak self] in self?.pageDidChange(to: $0) }
        edits.onFormat = { [weak self] in self?.bar.format = $0 }
        bar.run = { [weak self] in self?.perform($0, with: $1) }
        place.onChange = { [weak self] in self?.view.window?.invalidateRestorableState() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(settingsDidChange), name: UserDefaults.didChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(self, selector: #selector(themeDidChange), name: ThemeService.didChange, object: nil)
    }

    isolated deinit {
        refresh?.cancel()
    }

    // MARK: Contents

    /// Shows `markdown`, keeping the place on the page. Relative links and pictures start from `baseURL`, the file itself.
    func update(markdown: String, baseURL: URL?) {
        loadViewIfNeeded()
        let markdown = markdown.replacing("\r\n", with: "\n")
        // An edit made on the page comes back here once it is in the document.
        if isEditing, markdown == self.markdown, baseURL == self.baseURL { return }
        self.markdown = markdown
        bar.fileURL = baseURL
        refresh?.cancel()
        refresh = Task { [weak self, renderer] in
            let html = await renderer.html(from: markdown)
            guard !Task.isCancelled else { return }
            await self?.show(html, baseURL: baseURL)
        }
    }

    /// Puts what is written on `line`, counted from 1, at the top.
    func scrollToLine(_ line: Double) {
        guard pageState == .ready, html != nil else {
            waitingLine = line
            return
        }
        run("scrollToLine(line)", ["line": line])
    }

    func focus() {
        // A hidden view cannot take the keyboard, so its superview holds it until the page is there.
        view.window?.makeFirstResponder(webView?.isHidden == false ? webView : view)
    }

    private func show(_ html: String, baseURL: URL?) async {
        if webView == nil {
            guard let configuration = try? await PreviewPageService.configuration(place: place, edits: edits) else {
                notice.isHidden = false
                return
            }
            guard !Task.isCancelled else { return }
            addWebView(configuration)
        }
        self.html = html
        if pageState == .none || baseURL != self.baseURL {
            self.baseURL = baseURL
            loadPage()
        } else if pageState == .ready {
            fillPage()
        }
    }

    private func addWebView(_ configuration: WKWebViewConfiguration) {
        let webView = PreviewWebPage(frame: view.bounds, configuration: configuration)
        webView.navigationDelegate = self
        webView.onDismiss = { [weak self] in
            guard let self, hasFindMark else { return }
            clearFindMark()
        }
        webView.canUndoEdit = { [weak self] in self?.bar.format.canUndo == true }
        webView.canRedoEdit = { [weak self] in self?.bar.format.canRedo == true }
        webView.onCommand = { [weak self] in self?.perform($0) }
        webView.isEditingPage = isEditing
        // A link preview loads the linked page.
        webView.allowsLinkPreview = false
        webView.setAccessibilityLabel("Formatted Markdown")
        // Hidden until it has content, because an empty web view draws white.
        webView.isHidden = true
        background.page = webView
        self.webView = webView
        matchTextSize()
    }

    private func loadPage() {
        if waitingLine == nil { waitingLine = place.line }
        pageState = .requested
        isEditorOpen = false
        webView?.loadHTMLString(PreviewPageConstants.page(theme: ThemeService.shared.theme), baseURL: baseURL)
    }

    private func fillPage() {
        guard let html, let webView else { return }
        if isEditing { fillEditor() } else { run("show(html)", ["html": html]) }
        if let line = waitingLine {
            waitingLine = nil
            scrollToLine(line)
        }
        notice.isHidden = true
        guard webView.isHidden else { return }
        webView.isHidden = false
        if view.window?.firstResponder === view { focus() }
    }

    private func run(_ script: String, _ arguments: [String: Any]) {
        webView?.callAsyncJavaScript(script, arguments: arguments, in: nil, in: PreviewPageService.world)
    }

    // MARK: Restoration

    override func encodeRestorableState(with coder: NSCoder) {
        super.encodeRestorableState(with: coder)
        coder.encode(waitingLine ?? place.line, forKey: Self.placeKey)
    }

    override func restoreState(with coder: NSCoder) {
        super.restoreState(with: coder)
        if coder.containsValue(forKey: Self.placeKey) { scrollToLine(coder.decodeDouble(forKey: Self.placeKey)) }
    }

    // MARK: Commands

    override func performTextFinderAction(_ sender: Any?) {
        guard let item = sender as? any NSValidatedUserInterfaceItem else { return }
        switch NSTextFinder.Action(rawValue: item.tag) {
        case .showFindInterface: showFindBar()
        case .nextMatch: find(backwards: false)
        case .previousMatch: find(backwards: true)
        case .setSearchString: findSelection()
        default: break
        }
    }

    /// What to find, shared with other apps.
    private var findText: String {
        get { NSPasteboard(name: .find).string(forType: .string) ?? "" }
        set {
            let pasteboard = NSPasteboard(name: .find)
            pasteboard.clearContents()
            pasteboard.setString(newValue, forType: .string)
        }
    }

    private func showFindBar() {
        findBar.text = findText
        findBar.showsNotFound = false
        background.findBar = findBar
        findBar.focus()
    }

    private func find(backwards: Bool) {
        let text = findText
        guard let webView, !text.isEmpty else { return }
        let configuration = WKFindConfiguration()
        configuration.backwards = backwards
        run("showFindMark()", [:])
        webView.find(text, configuration: configuration) { [weak self] result in
            guard let self else { return }
            hasFindMark = result.matchFound
            findBar.showsNotFound = !result.matchFound
            if !result.matchFound, background.findBar == nil { NSSound.beep() }
        }
    }

    private func findSelection() {
        Task {
            let selection = try? await webView?.callAsyncJavaScript(
                "return getSelection().toString()", arguments: [:], in: nil, contentWorld: PreviewPageService.world
            )
            guard let text = selection as? String, !text.isEmpty else { return NSSound.beep() }
            findText = text
            findBar.text = text
            findBar.showsNotFound = false
        }
    }

    func findBarDidChangeText(_ findBar: PreviewFindBar) {
        findBar.showsNotFound = false
        guard !findBar.text.isEmpty else { return clearFindMark() }
        findText = findBar.text
        // A longer text may still match where the shorter one did.
        run("getSelection().rangeCount && getSelection().collapseToStart()", [:])
        find(backwards: false)
    }

    func findBar(_ findBar: PreviewFindBar, findBackwards: Bool) {
        find(backwards: findBackwards)
    }

    func findBarDidClose(_ findBar: PreviewFindBar) {
        background.findBar = nil
        clearFindMark()
        focus()
    }

    /// WebKit takes its mark away only when a find comes to nothing.
    private func clearFindMark() {
        hasFindMark = false
        run("beginClearingFindMark()", [:])
        webView?.find("\u{10FFFF}", configuration: WKFindConfiguration()) { [weak self] _ in
            self?.run("endClearingFindMark()", [:])
        }
    }

    @objc func increaseTextSize(_ sender: Any?) {
        textSizeOffset = min(textSize + 1, Self.textSizes.upperBound) - settingsTextSize
        matchTextSize()
    }

    @objc func decreaseTextSize(_ sender: Any?) {
        textSizeOffset = max(textSize - 1, Self.textSizes.lowerBound) - settingsTextSize
        matchTextSize()
    }

    @objc func resetTextSize(_ sender: Any?) {
        textSizeOffset = 0
        matchTextSize()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(formatPage(_:)) { return validateFormatItem(menuItem) }
        guard menuItem.action == #selector(performTextFinderAction(_:)) else { return true }
        return switch NSTextFinder.Action(rawValue: menuItem.tag) {
        case .showFindInterface, .setSearchString: true
        case .nextMatch, .previousMatch: !findText.isEmpty
        default: false
        }
    }

    func printOperation(fileName: String, printInfo: NSPrintInfo) -> NSPrintOperation? {
        guard pageState == .ready, let webView else { return nil }
        return PrintService.operation(page: webView, fileName: fileName, printInfo: printInfo)
    }

    /// Called on whichever thread wrote the setting.
    @objc private nonisolated func settingsDidChange() {
        Task { @MainActor [weak self] in self?.matchTextSize() }
    }

    @objc private func themeDidChange() {
        notice.textColor = ThemeService.shared.theme.gutterText
        background.needsDisplay = true
        if pageState == .ready {
            run("setStyle(style)", ["style": PreviewPageConstants.style(theme: ThemeService.shared.theme)])
        } else if webView != nil, html != nil {
            loadPage()
        }
    }

    private var settingsTextSize: Double {
        let size = UserDefaults.standard.double(forKey: SettingsConstants.textSizeKey)
        return size > 0 ? size : Self.standardTextSize
    }

    private var textSize: Double {
        min(max(settingsTextSize + textSizeOffset, Self.textSizes.lowerBound), Self.textSizes.upperBound)
    }

    private func matchTextSize() {
        let zoom = textSize / Self.standardTextSize
        if let webView, webView.pageZoom != zoom { webView.pageZoom = zoom }
    }

    // MARK: Editing

    /// Turns the page into its own editor and back, at the same place.
    func setEditing(_ isOn: Bool) {
        guard isOn != isEditing else { return }
        if isOn {
            isEditing = true
            webView?.isEditingPage = true
            background.formatBar = NSHostingView(rootView: PageFormatBar(model: bar))
            if pageState == .ready { fillEditor() }
            onEditingChange?()
            focus()
        } else {
            Task { await finishEditing() }
        }
    }

    private func closeEditor() {
        isEditing = false
        isEditorOpen = false
        webView?.isEditingPage = false
        background.formatBar = nil
        onEditingChange?()
    }

    private func fillEditor() {
        let arguments: [String: Any] = ["text": markdown, "settingsLines": MarkdownRenderService.frontMatterLength(of: markdown)]
        guard !isEditorOpen else { return run("editor.setText(text, settingsLines)", arguments) }
        guard let program = try? PageEditorConstants.program() else { return }
        isEditorOpen = true
        webView?.evaluateJavaScript(program + "; null", in: nil, in: PreviewPageService.world)
        run("startEditing(text, settingsLines)", arguments)
    }

    /// The last keys may still be on their way, so the page is asked for its text before it is shown for reading.
    private func finishEditing() async {
        if isEditorOpen, let webView {
            let text = try? await webView.callAsyncJavaScript("return editor?.text", arguments: [:], in: nil, contentWorld: PreviewPageService.world)
            if let text = text as? String { pageDidChange(to: text) }
        }
        let html = await renderer.html(from: markdown)
        self.html = html
        closeEditor()
        if pageState == .ready { run("stopEditing(html)", ["html": html]) }
        focus()
    }

    private func pageDidChange(to text: String) {
        guard isEditing, text != markdown else { return }
        markdown = text
        onEdit?(text)
    }

    func perform(_ command: PageCommand, with value: [String: String] = [:]) {
        guard isEditorOpen else { return }
        view.window?.makeFirstResponder(webView)
        run("editor.run(name, value)", ["name": command.rawValue, "value": value])
    }

    /// The Format menu's items, each named after its command.
    @objc func formatPage(_ sender: NSMenuItem) {
        guard let command = (sender.representedObject as? String).flatMap(PageCommand.init) else { return }
        switch command {
        case .link: bar.asksForLink = true
        case .image: bar.asksForImage = true
        default: perform(command)
        }
    }

    private func validateFormatItem(_ item: NSMenuItem) -> Bool {
        guard isEditing, let command = (item.representedObject as? String).flatMap(PageCommand.init) else {
            item.state = .off
            return false
        }
        item.state = bar.format.isOn(command) ? .on : .off
        return bar.format.allows(command)
    }

    // MARK: Web view

    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        if pageState == .requested, navigationAction.navigationType == .other {
            pageState = .loading
            return .allow
        }
        return .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageState = .ready
        fillPage()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        pageState = .none
        guard let html else { return }
        // Text that ends the page every time would restart it forever.
        guard html != fatalHTML else {
            if isEditing { closeEditor() }
            notice.isHidden = false
            webView.isHidden = true
            return
        }
        fatalHTML = html
        loadPage()
    }
}
