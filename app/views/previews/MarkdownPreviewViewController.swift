import AppKit
import WebKit

final class MarkdownPreviewViewController: NSViewController, WKNavigationDelegate {
    private static let byteLimit = 1_000_000
    private static let updateDelay = Duration.milliseconds(150)
    /// The text size at which the preview has its natural size.
    private static let standardTextSize = 13.0

    private let renderer = MarkdownRenderService()
    private let notice = NSTextField(labelWithString: "")
    private var webView: PreviewWebView?
    private var pageState = PageState.none
    private var baseURL: URL?
    private var html: String?
    /// What the page showed when its process last died.
    private var fatalHTML: String?
    /// The last line asked for while no page could scroll to it.
    private var waitingLine: Int?
    private var refresh: Task<Void, Never>?

    private enum PageState {
        case none, requested, loading, ready
    }

    override func loadView() {
        view = PreviewBackgroundView()
        notice.textColor = Theme.standard.gutterText
        notice.isHidden = true
        notice.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(notice)
        NSLayoutConstraint.activate([
            notice.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            notice.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            notice.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
        ])
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(
            self, selector: #selector(settingsDidChange), name: UserDefaults.didChangeNotification, object: nil
        )
    }

    /// Called on whichever thread wrote the setting.
    @objc private nonisolated func settingsDidChange() {
        Task { @MainActor [weak self] in self?.matchTextSize() }
    }

    private func matchTextSize() {
        let size = UserDefaults.standard.double(forKey: SettingsConstants.textSizeKey)
        let zoom = size > 0 ? size / Self.standardTextSize : 1
        if let webView, webView.pageZoom != zoom { webView.pageZoom = zoom }
    }

    /// Shows `markdown` shortly after the last call. `baseURL` is the file, or its folder, that relative links start from.
    func update(markdown: String, baseURL: URL?) {
        loadViewIfNeeded()
        refresh?.cancel()
        guard markdown.utf8.count <= Self.byteLimit else {
            html = nil
            show(notice: "Preview is paused for files over 1 MB.")
            return
        }
        let isNewPage = html == nil || baseURL != self.baseURL
        refresh = Task { [weak self, renderer] in
            if !isNewPage { try? await Task.sleep(for: Self.updateDelay) }
            guard !Task.isCancelled else { return }
            let html = await renderer.html(from: markdown)
            guard !Task.isCancelled else { return }
            await self?.show(html, baseURL: baseURL)
        }
    }

    /// Puts the block written on `line`, counted from 1, at the top.
    func scrollToLine(_ line: Int) {
        guard pageState == .ready, html != nil else {
            waitingLine = line
            return
        }
        run("scrollToLine(line)", ["line": line])
    }

    private func show(_ html: String, baseURL: URL?) async {
        if webView == nil {
            guard let configuration = try? await PreviewPageService.configuration() else {
                show(notice: "The preview could not be opened.")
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

    private func show(notice text: String) {
        notice.stringValue = text
        notice.isHidden = false
        webView?.isHidden = true
    }

    private func addWebView(_ configuration: WKWebViewConfiguration) {
        let webView = PreviewWebView(frame: view.bounds, configuration: configuration)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        // A link preview loads the linked page.
        webView.allowsLinkPreview = false
        webView.setAccessibilityLabel("Markdown Preview")
        // Hidden until it has content, because an empty web view draws white.
        webView.isHidden = true
        view.addSubview(webView)
        self.webView = webView
        matchTextSize()
    }

    private func loadPage() {
        pageState = .requested
        webView?.loadHTMLString(PreviewPageService.page, baseURL: baseURL)
    }

    private func fillPage() {
        guard let html else { return }
        run("show(html)", ["html": html])
        if let line = waitingLine {
            waitingLine = nil
            scrollToLine(line)
        }
        notice.isHidden = true
        webView?.isHidden = false
    }

    private func run(_ script: String, _ arguments: [String: Any]) {
        webView?.callAsyncJavaScript(script, arguments: arguments, in: nil, in: PreviewPageService.world)
    }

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
            show(notice: "The preview could not be opened.")
            return
        }
        fatalHTML = html
        loadPage()
    }
}
