import SwiftUI

@Observable
final class PageFormatModel {
    var format = PageFormat()
    /// Set by the menus to open the same fields as the buttons do.
    var asksForLink = false
    var asksForImage = false
    var fileURL: URL?
    var run: (PageCommand, [String: String]) -> Void = { _, _ in }
}

/// The styles and blocks of a page, above it while it is edited.
struct PageFormatBar: View {
    static let height: CGFloat = 38

    @Bindable var model: PageFormatModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(isCompact: false)
            row(isCompact: true)
            shortRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .frame(height: Self.height)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func row(isCompact: Bool) -> some View {
        HStack(spacing: 2) {
            blockMenu
            separator
            ForEach(PageCommand.styles, id: \.self, content: toggle)
            separator
            fieldButton(.link, isPresented: $model.asksForLink) { LinkFields(model: model) }
            fieldButton(.image, isPresented: $model.asksForImage) { ImageFields(model: model) }
            separator
            if isCompact { listMenu } else { ForEach(PageCommand.lists, id: \.self, content: toggle) }
            separator
            tableMenu
            insertMenu
        }
        .fixedSize()
    }

    /// For a narrow page. What does not fit is in the menus.
    private var shortRow: some View {
        HStack(spacing: 2) {
            blockMenu
            BarButton(command: .bold, isOn: model.format.isOn(.bold)) { model.run(.bold, [:]) }.disabled(!model.format.allows(.bold))
            BarButton(command: .italic, isOn: model.format.isOn(.italic)) { model.run(.italic, [:]) }.disabled(!model.format.allows(.italic))
            iconMenu("Text Style", symbol: "textformat") { items([.strike, .code, .clearFormatting]) }
            listMenu
            tableMenu
            iconMenu("Insert", symbol: "plus") {
                Button(PageCommand.link.title) { model.asksForLink = true }.disabled(!model.format.allows(.link))
                Button(PageCommand.image.title) { model.asksForImage = true }.disabled(!model.format.allows(.image))
                Divider()
                items(PageCommand.inserts)
            }
            .background { Color.clear.popover(isPresented: $model.asksForLink, arrowEdge: .bottom) { LinkFields(model: model) } }
            .background { Color.clear.popover(isPresented: $model.asksForImage, arrowEdge: .bottom) { ImageFields(model: model) } }
        }
        .fixedSize()
    }

    private var separator: some View { Divider().frame(height: 16).padding(.horizontal, 5) }

    private var blockTitle: String {
        if model.format.inTable { return "Table" }
        if model.format.block == "properties" { return "Properties" }
        if model.format.block == "definition" { return "Link List" }
        let block = PageCommand(rawValue: model.format.block) ?? .paragraph
        return block == .paragraph && model.format.isQuote ? PageCommand.quote.title : block.title
    }

    private var blockMenu: some View {
        Menu(blockTitle) {
            items(PageCommand.blocks)
            Divider()
            items([.quote, .codeBlock])
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .frame(width: 92, alignment: .leading)
        .disabled(model.format.inTable || model.format.block == "properties")
        .accessibilityLabel("Style: \(blockTitle)")
    }

    private var listMenu: some View {
        iconMenu("Lists", symbol: "list.bullet") { items(PageCommand.lists) }
    }

    private var tableMenu: some View {
        iconMenu("Table", symbol: PageCommand.table.symbol) {
            if model.format.inTable {
                items(PageCommand.rows)
                Divider()
                items(PageCommand.columns)
                Divider()
                items(PageCommand.aligns)
                Divider()
                items([.deleteTable])
            } else {
                Button("Insert Table") { model.run(.table, [:]) }.disabled(!model.format.allows(.table))
            }
        }
    }

    private var insertMenu: some View {
        iconMenu("Insert", symbol: "plus") { items(PageCommand.inserts) }
    }

    private func iconMenu(_ title: String, symbol: String, @ViewBuilder content: () -> some View) -> some View {
        Menu(content: content) { Label(title, systemImage: symbol).labelStyle(.iconOnly) }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .fixedSize()
            .padding(.horizontal, 4)
            .help(title)
    }

    private func items(_ commands: [PageCommand]) -> some View {
        ForEach(commands, id: \.self) { command in
            Toggle(command.title, isOn: Binding { model.format.isOn(command) } set: { _ in model.run(command, [:]) })
                .disabled(!model.format.allows(command))
        }
    }

    private func toggle(_ command: PageCommand) -> some View {
        BarButton(command: command, isOn: model.format.isOn(command)) { model.run(command, [:]) }
            .disabled(!model.format.allows(command))
    }

    private func fieldButton(_ command: PageCommand, isPresented: Binding<Bool>, @ViewBuilder fields: @escaping () -> some View) -> some View {
        BarButton(command: command, isOn: model.format.isOn(command)) { isPresented.wrappedValue = true }
            .disabled(!model.format.allows(command))
            .popover(isPresented: isPresented, arrowEdge: .bottom, content: fields)
    }
}

private struct BarButton: View {
    let command: PageCommand
    let isOn: Bool
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Label(command.title, systemImage: command.symbol)
                .labelStyle(.iconOnly)
                .frame(width: 28, height: 24)
                .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .background(.primary.opacity(isOn ? 0.12 : isHovered && isEnabled ? 0.07 : 0), in: .rect(cornerRadius: 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.35)
        .onHover { isHovered = $0 }
        .help(command.title.replacing("…", with: ""))
        .accessibilityLabel(command.title.replacing("…", with: ""))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
