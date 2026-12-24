import SwiftUI

/// The files open in this window, shown while it has no folder.
struct OpenFileList: View {
    let model: NavigatorModel
    let select: (ObjectIdentifier) -> Void
    let showFolder: (URL) -> Void
    let chooseFolder: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            List(selection: selection) {
                Section("Open Files") {
                    ForEach(model.openFiles) { file in
                        Label {
                            Text(file.name).lineLimit(1).truncationMode(.middle)
                        } icon: {
                            Image(systemName: FileSymbol.name(forFileNamed: file.name)).foregroundStyle(.secondary)
                        }
                        .help(file.name)
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            VStack(spacing: 8) {
                if let folder = model.enclosingFolder {
                    Button { showFolder(folder) } label: {
                        Text("Show “\(folder.lastPathComponent)” Folder").lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity)
                    }
                    .help("Shows the files beside this one")
                }
                Button(action: chooseFolder) { Text("Open Folder…").frame(maxWidth: .infinity) }
            }
            .padding(12)
        }
    }

    private var selection: Binding<ObjectIdentifier?> {
        Binding { model.openFiles.first(where: \.isCurrent)?.id } set: { id in
            if let id { select(id) }
        }
    }
}
