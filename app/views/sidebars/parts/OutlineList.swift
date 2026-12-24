import SwiftUI

struct OutlineList: View {
    let model: NavigatorModel
    let open: (OutlineItem) -> Void

    var body: some View {
        if model.outline.isEmpty {
            Text(model.hasFile ? "Headings and functions of the file appear here." : "Open a file to see its outline.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { scroll in
                List(model.outline, selection: selection) { item in
                    Label {
                        Text(item.title).lineLimit(1).truncationMode(.tail)
                    } icon: {
                        Image(systemName: item.kind.symbol).foregroundStyle(.secondary).imageScale(.small)
                    }
                    .padding(.leading, CGFloat(item.level) * 14)
                    .help(item.title)
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .onChange(of: model.currentItem) { _, id in
                    if let id { scroll.scrollTo(id) }
                }
            }
        }
    }

    /// Follows the cursor, and moves it when a row is chosen.
    private var selection: Binding<OutlineItem.ID?> {
        Binding { model.currentItem } set: { id in
            if let item = model.outline.first(where: { $0.id == id }) { open(item) }
        }
    }
}
