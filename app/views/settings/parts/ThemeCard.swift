import SwiftUI

/// A theme as a few lines of code in its colors.
struct ThemeCard: View {
    let theme: Theme
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 6) {
                sample
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: isSelected ? 3 : 1)
                    }
                Text(theme.name).fontWeight(isSelected ? .semibold : .regular)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var sample: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(word("// Say hello", .comment))")
            Text("\(word("func", .keyword)) \(word("greet", .function))(\(word("name", .property)))")
            Text("  \(word("return", .keyword)) \(word("\"Hello\"", .string))")
            Text("  \(word("count", .variable)) = \(word("42", .number))")
        }
        .font(.system(size: 10, design: .monospaced))
        .foregroundStyle(Color(nsColor: theme.text))
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(nsColor: theme.background), in: .rect(cornerRadius: 8))
    }

    private func word(_ text: String, _ kind: TokenKind) -> Text {
        Text(text).foregroundStyle(Color(nsColor: theme.color(for: kind)))
    }
}
