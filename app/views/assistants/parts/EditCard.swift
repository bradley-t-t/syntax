import SwiftUI

/// A change to the file, shown line by line, to apply or discard.
struct EditCard: View {
    let edit: FileEdit
    let isComplete: Bool
    let state: FileEdit.State
    let apply: () -> Void
    let discard: () -> Void
    let undo: () -> Void

    @State private var showsAll = false

    private static let briefCount = 14

    var body: some View {
        let lines = ChangedLineUtility.lines(of: edit)
        VStack(alignment: .leading, spacing: 0) {
            header(lines).padding(.horizontal, 10).padding(.vertical, 7)
            Divider()
            changes(lines)
            if isComplete {
                Divider()
                footer.padding(.horizontal, 10).padding(.vertical, 8)
            }
        }
        .background(Color(nsColor: ThemeService.shared.theme.background), in: .rect(cornerRadius: 8))
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
        .opacity(isDiscarded ? 0.6 : 1)
    }

    private var isDiscarded: Bool {
        if case .discarded = state { true } else { false }
    }

    private func header(_ lines: [ChangedLine]) -> some View {
        HStack(spacing: 8) {
            Label("Change", systemImage: "pencil.line").font(.callout.weight(.medium))
            Spacer()
            if isComplete {
                Text("+\(lines.count { $0.kind == .added })").foregroundStyle(.green)
                Text("−\(lines.count { $0.kind == .removed })").foregroundStyle(.red)
            } else {
                ProgressView().controlSize(.mini)
            }
        }
        .font(.callout.monospacedDigit())
    }

    @ViewBuilder
    private func changes(_ lines: [ChangedLine]) -> some View {
        // While the change arrives, its first half would all look removed.
        let shown = showsAll || !isComplete ? lines.suffix(isComplete ? lines.count : Self.briefCount) : lines.prefix(Self.briefCount)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown) { line in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(isComplete ? line.kind.mark : " ").foregroundStyle(.quiet)
                    Text(line.text.isEmpty ? " " : line.text)
                        .foregroundStyle(Color(nsColor: ThemeService.shared.theme.text))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 1)
                .background(isComplete ? Self.color(of: line.kind) : .clear, in: .rect)
                .accessibilityElement(children: .combine)
            }
            if isComplete, lines.count > Self.briefCount {
                Button(showsAll ? "Show Less" : "Show All \(lines.count) Lines") { showsAll.toggle() }
                    .buttonStyle(.link)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .textSelection(.enabled)
        .padding(.vertical, 6)
    }

    private static func color(of kind: ChangedLine.Kind) -> Color {
        switch kind {
        case .same: .clear
        case .removed: .red.opacity(0.14)
        case .added: .green.opacity(0.16)
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch state {
        case .waiting:
            HStack {
                Button("Apply", action: apply).buttonStyle(.borderedProminent)
                Button("Discard", action: discard)
                Spacer()
            }
            .controlSize(.small)
        case .applied:
            HStack {
                Label("Applied", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Spacer()
                Button("Undo", action: undo).controlSize(.small)
            }
            .font(.callout)
        case .discarded:
            HStack {
                Text("Discarded").foregroundStyle(.quiet)
                Spacer()
                Button("Apply", action: apply).controlSize(.small)
            }
            .font(.callout)
        case .failed(let reason):
            HStack(alignment: .firstTextBaseline) {
                Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Try Again", action: apply).controlSize(.small)
            }
            .font(.callout)
        }
    }
}
