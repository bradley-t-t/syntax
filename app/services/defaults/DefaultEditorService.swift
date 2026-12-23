import AppKit
import UniformTypeIdentifiers

@MainActor
@Observable
final class DefaultEditorService {
    struct FileKind: Identifiable, Sendable {
        let name: String
        var isPlural = false
        /// Shown under the name. Select All leaves out a kind that has one.
        var warning: String?
        let types: [String]

        var id: String { name }
    }

    /// What opens one file extension of a type.
    struct Opener: Sendable {
        /// Nil for a type whose files have no extension.
        let fileExtension: String?
        let app: URL?
    }

    struct Progress {
        let number: Int
        let total: Int
        let kind: FileKind
        var isStopping = false
    }

    struct Outcome {
        let changed: Int
        let total: Int
        let wasStopped: Bool
        /// The kinds with a type that macOS was asked about and that still opens elsewhere.
        let unchangedKinds: [FileKind]
    }

    static let shared = DefaultEditorService()

    static let recommendedKinds = [
        FileKind(name: "Markdown", types: ["net.daringfireball.markdown", "com.taylorurl.syntax.markdown-variant"]),
        FileKind(name: "Plain text", types: ["public.plain-text"]),
        FileKind(name: "YAML", types: ["public.yaml"]),
    ]

    // public.mpeg-2-transport-stream is absent: it covers .ts, and taking it would take video files too.
    static let kinds = recommendedKinds + [
        FileKind(name: "JSON", types: ["public.json", "public.ndjson", "public.geojson", "com.taylorurl.syntax.json-variant"]),
        FileKind(
            name: "TOML and configuration files", isPlural: true,
            types: ["public.toml", "com.microsoft.ini", "com.taylorurl.syntax.configuration"]),
        FileKind(
            name: "JavaScript, JSX, and TSX", isPlural: true,
            types: [
                "com.netscape.javascript-source", "com.microsoft.typescript", "com.taylorurl.syntax.jsx",
                "com.taylorurl.syntax.commonjs", "com.taylorurl.syntax.typescript-module",
            ]),
        FileKind(name: "Python", types: ["public.python-script"]),
        FileKind(
            name: "Shell scripts", isPlural: true,
            types: [
                "public.shell-script", "public.bash-script", "public.zsh-script", "public.ksh-script", "public.csh-script",
                "com.taylorurl.syntax.fish-script",
            ]),
        FileKind(name: "SQL", types: ["org.iso.sql"]),
        FileKind(name: "CSS and stylesheets", isPlural: true, types: ["public.css", "com.taylorurl.syntax.stylesheet"]),
        FileKind(name: "XML", types: ["public.xml", "com.taylorurl.syntax.xml-schema"]),
        FileKind(name: "Property lists", isPlural: true, types: ["com.apple.property-list"]),
        FileKind(name: "Swift", types: ["public.swift-source"]),
        FileKind(
            name: "C, C++, and Objective-C", isPlural: true,
            types: [
                "public.c-source", "public.c-header", "public.c-plus-plus-source", "public.c-plus-plus-header",
                "public.objective-c-source", "public.objective-c-plus-plus-source",
            ]),
        FileKind(
            name: "Java, Ruby, Perl, and PHP", isPlural: true,
            types: ["com.sun.java-source", "public.ruby-script", "public.perl-script", "public.php-script"]),
        FileKind(name: "Makefiles and patches", isPlural: true, types: ["public.make-source", "public.patch-file"]),
        FileKind(name: "Other source code", types: ["com.taylorurl.syntax.source"]),
        FileKind(name: "Logs", isPlural: true, types: ["com.apple.log"]),
        FileKind(name: "Files with no extension", isPlural: true, types: ["public.data"]),
        FileKind(
            name: "HTML", warning: "Double-clicking a page shows its source, not the page.",
            types: ["public.html", "public.xhtml"]),
        FileKind(
            name: "CSV and TSV", isPlural: true, warning: "Shown as text, not as a table.",
            types: ["public.comma-separated-values-text", "public.tab-separated-values-text"]),
        FileKind(name: "SVG", warning: "Shown as source, not as a picture.", types: ["public.svg-image"]),
    ]

    /// By type. A type that no file extension leads to is absent.
    private(set) var openers: [String: [Opener]] = [:]
    /// Stays set for as long as macOS waits for an answer from the user.
    private(set) var progress: Progress?

    /// True when every recommended kind opens in Syntax.
    var isDefaultEditor: Bool {
        withSamples { samples in
            Self.recommendedKinds.flatMap(\.types).allSatisfy { (findOpeners(of: $0, samples: samples) ?? []).allSatisfy(isSyntax) }
        }
    }

    /// Shows the kinds to choose from. Nothing changes until the user presses the button there.
    func makeDefaultEditor() async {
        SettingsWindowController.shared.showDefaultEditor()
    }

    /// Asks macOS about one type at a time, so its questions never stack up. Nil when there was nothing to ask.
    func makeDefault(for kinds: [FileKind]) async -> Outcome? {
        guard progress == nil else { return nil }
        refresh()
        let questions = kinds.flatMap { kind in typesToAsk(for: kind).map { (kind: kind, type: $0) } }
        guard !questions.isEmpty else { return nil }

        var askedTypes: Set<String> = []
        var wasStopped = false
        for (index, question) in questions.enumerated() {
            guard !opensInSyntax(question.type), let type = UTType(question.type) else { continue }
            progress = Progress(number: index + 1, total: questions.count, kind: question.kind)
            // A refusal is not an error here: what opens the type is read back afterwards.
            try? await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type)
            askedTypes.insert(question.type)
            refresh()
            wasStopped = progress?.isStopping == true && index + 1 < questions.count
            if wasStopped { break }
        }
        progress = nil
        return Outcome(
            changed: questions.count { opensInSyntax($0.type) },
            total: questions.count,
            wasStopped: wasStopped,
            unchangedKinds: kinds.filter { !askedTypes.isDisjoint(with: typesToAsk(for: $0)) })
    }

    /// The question that is already open belongs to macOS and stays.
    func stop() {
        progress?.isStopping = true
    }

    func refresh() {
        openers = withSamples { samples in
            Dictionary(
                uniqueKeysWithValues: Self.kinds.flatMap(\.types).compactMap { type in
                    findOpeners(of: type, samples: samples).map { (type, $0) }
                })
        }
    }

    /// The types of a kind with an extension that does not open in Syntax. macOS can ask one question for each.
    func typesToAsk(for kind: FileKind) -> [String] {
        kind.types.filter { openers[$0] != nil && !opensInSyntax($0) }
    }

    func isDone(_ kind: FileKind) -> Bool {
        let openers = openers(of: kind)
        return !openers.isEmpty && openers.allSatisfy(isSyntax)
    }

    func openers(of kind: FileKind) -> [Opener] {
        kind.types.flatMap { openers[$0] ?? [] }
    }

    func isSyntax(_ opener: Opener) -> Bool {
        guard let app = opener.app else { return false }
        return app == Bundle.main.bundleURL || Bundle(url: app)?.bundleIdentifier == Bundle.main.bundleIdentifier
    }

    private func opensInSyntax(_ type: String) -> Bool {
        openers[type]?.allSatisfy(isSyntax) == true
    }

    /// Asks about a real file for each extension, because macOS can keep a choice for one extension apart from its type's.
    private func findOpeners(of identifier: String, samples: URL) -> [Opener]? {
        guard let type = UTType(identifier) else { return nil }
        let extensions: [String?] =
            type == .data
            ? [nil]
            : (type.tags[.filenameExtension] ?? []).filter { UTType(filenameExtension: $0) == type }
        guard !extensions.isEmpty else { return nil }
        return extensions.map { fileExtension in
            let file = samples.appending(path: fileExtension.map { "sample.\($0)" } ?? "sample")
            FileManager.default.createFile(atPath: file.path, contents: nil)
            return Opener(fileExtension: fileExtension, app: NSWorkspace.shared.urlForApplication(toOpen: file))
        }
    }

    private func withSamples<Result>(_ body: (URL) -> Result) -> Result {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return body(folder)
    }
}
