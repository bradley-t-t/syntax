import SwiftUI
import UniformTypeIdentifiers

/// The words and the address of a link.
struct LinkFields: View {
    let model: PageFormatModel

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var address = ""
    @FocusState private var isInAddress: Bool

    var body: some View {
        Form {
            TextField("Text", text: $text, prompt: Text("Same as the address"))
            TextField("Address", text: $address, prompt: Text("https:// or a file")).focused($isInAddress)
            HStack {
                if model.format.link != nil { Button("Remove") { finish(.removeLink, [:]) } }
                Spacer()
                Button(model.format.link == nil ? "Add Link" : "Done", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(address.allSatisfy(\.isWhitespace))
            }
        }
        .fieldsLayout()
        .onAppear {
            text = model.format.link?.text ?? model.format.selectedText
            address = model.format.link?.href ?? ""
            isInAddress = true
        }
    }

    private func save() {
        finish(.link, ["href": address, "text": text])
    }

    private func finish(_ command: PageCommand, _ value: [String: String]) {
        dismiss()
        model.run(command, value)
    }
}

/// Where a picture is and what it shows.
struct ImageFields: View {
    let model: PageFormatModel

    @Environment(\.dismiss) private var dismiss
    @State private var description = ""
    @State private var address = ""
    @State private var isChoosing = false

    var body: some View {
        Form {
            LabeledContent("Picture") {
                HStack {
                    TextField("Picture", text: $address, prompt: Text("Address or file")).labelsHidden()
                    Button("Choose…") { isChoosing = true }
                }
            }
            TextField("Description", text: $description, prompt: Text("For anyone who cannot see it"))
            HStack {
                Spacer()
                Button(model.format.image == nil ? "Add Image" : "Done", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(address.allSatisfy(\.isWhitespace))
            }
        }
        .fieldsLayout()
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.image]) { result in
            if case .success(let file) = result { address = Self.address(of: file, from: model.fileURL) }
        }
        .onAppear {
            description = model.format.image?.alt ?? ""
            address = model.format.image?.src ?? ""
        }
    }

    private func save() {
        dismiss()
        model.run(.image, ["src": address, "alt": description])
    }

    /// Written from the page's own folder, so the two can move together.
    private static func address(of file: URL, from page: URL?) -> String {
        guard let page else { return file.absoluteString }
        let folder = page.deletingLastPathComponent().standardizedFileURL.pathComponents
        let target = file.standardizedFileURL.pathComponents
        let shared = zip(folder, target).prefix { $0 == $1 }.count
        guard shared > 1 else { return file.absoluteString }
        let steps = Array(repeating: "..", count: folder.count - shared) + target.dropFirst(shared)
        return steps.map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? $0 }.joined(separator: "/")
    }
}

private extension View {
    func fieldsLayout() -> some View {
        textFieldStyle(.roundedBorder).padding(16).frame(width: 380)
    }
}
