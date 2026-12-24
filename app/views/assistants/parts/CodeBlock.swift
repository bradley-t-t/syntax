import SwiftUI

/// Code in a reply that is not a change to the file.
struct CodeBlock: View {
    let code: String

    var body: some View {
        let theme = ThemeService.shared.theme
        Text(code)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color(nsColor: theme.text))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .padding(.trailing, 20)
            .background(Color(nsColor: theme.background), in: .rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
            .overlay(alignment: .topTrailing) {
                Button("Copy", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .controlSize(.small)
                .padding(8)
                .help("Copy")
            }
    }
}
