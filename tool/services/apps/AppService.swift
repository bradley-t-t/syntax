import AppKit

/// The app that holds this command in Contents/Helpers.
@MainActor
struct AppService {
    private let bundle: Bundle

    init() throws(CommandFailure) {
        // The command is usually run through a link, so the link is followed first.
        let command = Bundle.main.executableURL?.resolvingSymlinksInPath()
        let app = command?.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard let app, app.pathExtension == "app", let bundle = Bundle(url: app) else {
            throw CommandFailure(message: "this command only works from inside Syntax.app")
        }
        self.bundle = bundle
    }

    var version: String {
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return "Syntax \(version) (\(build))"
    }

    func open(_ targets: [OpenTarget]) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        guard !targets.isEmpty else {
            _ = try await NSWorkspace.shared.openApplication(at: bundle.bundleURL, configuration: configuration)
            return
        }
        let items = targets.compactMap { if case .item(let url) = $0 { url } else { nil } }
        // Folders go apart from files: files sent together with a folder do not all reach the app.
        for group in [items.filter(\.hasDirectoryPath), items.filter { !$0.hasDirectoryPath }] where !group.isEmpty {
            _ = try await NSWorkspace.shared.open(group, withApplicationAt: bundle.bundleURL, configuration: configuration)
        }
        for case .position(let url, let line, let column) in targets {
            let link = Self.link(to: url, line: line, column: column)
            _ = try await NSWorkspace.shared.open([link], withApplicationAt: bundle.bundleURL, configuration: configuration)
        }
    }

    private static func link(to url: URL, line: Int, column: Int) -> URL {
        var link = URLComponents()
        link.scheme = "syntax"
        link.host = "open"
        link.queryItems = [
            URLQueryItem(name: "path", value: url.path(percentEncoded: false)),
            URLQueryItem(name: "line", value: String(line)),
            URLQueryItem(name: "column", value: String(column)),
        ]
        return link.url!
    }
}
