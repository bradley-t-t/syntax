import SwiftUI

struct DefaultEditorSettingsView: View {
    typealias FileKind = DefaultEditorService.FileKind

    /// The label names its own colors, because a disabled checkbox would fade them all while the questions run.
    private static let noteColor = Color(nsColor: .secondaryLabelColor)

    private let service = DefaultEditorService.shared
    @State private var chosen = Set(DefaultEditorService.recommendedKinds.map(\.id))
    @State private var outcome: DefaultEditorService.Outcome?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Open these files in Syntax").font(.headline)
                    Spacer()
                    Button("Select All", action: selectAll)
                        .controlSize(.small)
                        .disabled(isRunning)
                }
                list
                VStack(alignment: .leading, spacing: 4) {
                    Text("macOS treats .ts files as video, so they are not listed. In Syntax, choose File > Open to edit one.")
                    Text("To choose another app later, select a file in Finder, choose File > Get Info, and change Open With.")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            Divider()
            actionBar
        }
        .frame(width: 640, height: 610)
        .onAppear(perform: service.refresh)
        // macOS must not raise a new question while this pane is out of sight.
        .onDisappear(perform: service.stop)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didHideNotification)) { _ in
            service.stop()
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(DefaultEditorService.kinds) { kind in
                    if kind.id != DefaultEditorService.kinds.first?.id {
                        Divider().padding(.leading, 32)
                    }
                    row(for: kind)
                }
            }
            .padding(.vertical, 4)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
    }

    private func row(for kind: FileKind) -> some View {
        let isDone = service.isDone(kind)
        let count = service.typesToAsk(for: kind).count
        return HStack(alignment: .firstTextBaseline, spacing: 16) {
            Toggle(isOn: isDone ? .constant(true) : isChosen(kind)) {
                Text(kind.name).foregroundStyle(Color(nsColor: isDone ? .disabledControlTextColor : .labelColor))
                if !isDone {
                    Text(currentApps(for: kind)).foregroundStyle(Self.noteColor)
                }
                if let warning = kind.warning {
                    Text(warning).foregroundStyle(Self.noteColor)
                }
            }
            .toggleStyle(.checkbox)
            .disabled(isDone || isRunning)
            .help(currentApps(for: kind, showsAllExtensions: true))
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(isDone ? "Syntax" : "\(count) \(count == 1 ? "question" : "questions")")
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(status)
                Text(guidance)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let progress = service.progress {
                ProgressView().controlSize(.small)
                Button("Stop", action: service.stop)
                    .keyboardShortcut(.cancelAction)
                    .disabled(progress.isStopping)
            } else {
                DefaultButtonView(title: "Make Default", action: makeDefault)
                    .fixedSize()
                    .disabled(questionCount == 0)
            }
        }
        .frame(minHeight: 34)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var isRunning: Bool { service.progress != nil }

    private var chosenKinds: [FileKind] {
        DefaultEditorService.kinds.filter { chosen.contains($0.id) }
    }

    /// Done kinds are drawn ticked, whether or not they were chosen.
    private var hasTickedRow: Bool {
        DefaultEditorService.kinds.contains { chosen.contains($0.id) || service.isDone($0) }
    }

    private var questionCount: Int {
        chosenKinds.reduce(0) { $0 + service.typesToAsk(for: $1).count }
    }

    // MARK: Wording

    private var status: String {
        if let progress = service.progress {
            return progress.isStopping
                ? "Stopping after this question."
                : "Question \(progress.number) of \(progress.total): \(progress.kind.name)"
        }
        if let outcome { return text(for: outcome) }
        if questionCount > 0 { return "\(fileTypes(questionCount)) selected" }
        return hasTickedRow ? "The selected files open in Syntax." : "No file types selected"
    }

    private var guidance: String {
        if let progress = service.progress {
            return progress.isStopping ? "The question from macOS is still open." : "Choose Use “Syntax” when macOS asks."
        }
        return switch questionCount {
        case 0 where DefaultEditorService.kinds.allSatisfy(service.isDone): "Every kind of file in the list opens in Syntax."
        case 0: "Select \(hasTickedRow ? "more" : "the") files that Syntax should open."
        case 1: "macOS may ask 1 question. Choose Use “Syntax”."
        default: "macOS asks up to \(questionCount) questions, one for each file type. Choose Use “Syntax” in each."
        }
    }

    private func text(for outcome: DefaultEditorService.Outcome) -> String {
        var sentences = outcome.wasStopped ? ["Stopped."] : []
        switch (outcome.changed, outcome.total) {
        case (0, 1): break
        case (1, 1): sentences.append("The file type now opens in Syntax.")
        case (2, 2): sentences.append("Both file types now open in Syntax.")
        case let (changed, total) where changed == total: sentences.append("All \(total) file types now open in Syntax.")
        case let (changed, total):
            sentences.append("\(changed) of \(total) file types now \(changed == 1 ? "opens" : "open") in Syntax.")
        }
        if outcome.unchangedKinds.count > 2 {
            sentences.append("The list shows what still opens in another app.")
        } else {
            sentences += outcome.unchangedKinds.map { kind in
                let others = service.openers(of: kind).filter { !service.isSyntax($0) }
                guard others.contains(where: { $0.app != nil }) else {
                    return "\(kind.name) still \(kind.isPlural ? "have" : "has") no app."
                }
                return "\(kind.name) still \(kind.isPlural ? "open" : "opens") in \(apps(for: others, namesLoneExtensions: false))."
            }
        }
        return sentences.joined(separator: " ")
    }

    private func currentApps(for kind: FileKind, showsAllExtensions: Bool = false) -> String {
        "Now: " + apps(for: service.openers(of: kind), showsAllExtensions: showsAllExtensions)
    }

    /// Names each app with the extensions it opens. `namesLoneExtensions` false leaves them out when there is one app.
    private func apps(
        for openers: [DefaultEditorService.Opener], showsAllExtensions: Bool = false, namesLoneExtensions: Bool = true
    ) -> String {
        var names: [String] = []
        var extensions: [String: [String]] = [:]
        for opener in openers {
            let name = service.isSyntax(opener) ? "Syntax" : opener.app.map(displayName) ?? "no app"
            if extensions[name] == nil { names.append(name) }
            extensions[name, default: []] += opener.fileExtension.map { [".\($0)"] } ?? []
        }
        let limit = showsAllExtensions ? Int.max : names.count == 1 ? 4 : 2
        return names.map { name in
            let all = extensions[name] ?? []
            guard !all.isEmpty, names.count > 1 || namesLoneExtensions else { return name }
            let extra = all.count - limit
            let shown = all.prefix(limit).joined(separator: ", ")
            return "\(name) (\(shown)\(extra > 0 ? " and \(extra) more" : ""))"
        }.joined(separator: ", ")
    }

    private func displayName(of app: URL) -> String {
        let name = FileManager.default.displayName(atPath: app.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private func fileTypes(_ count: Int) -> String {
        "\(count) file \(count == 1 ? "type" : "types")"
    }

    // MARK: Actions

    private func isChosen(_ kind: FileKind) -> Binding<Bool> {
        Binding {
            chosen.contains(kind.id)
        } set: { isOn in
            if isOn { chosen.insert(kind.id) } else { chosen.remove(kind.id) }
            outcome = nil
        }
    }

    private func selectAll() {
        chosen.formUnion(DefaultEditorService.kinds.filter { $0.warning == nil }.map(\.id))
        outcome = nil
    }

    private func makeDefault() {
        let kinds = chosenKinds
        outcome = nil
        Task { outcome = await service.makeDefault(for: kinds) }
    }
}
