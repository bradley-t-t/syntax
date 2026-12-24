import SwiftUI

struct GeneralSettingsView: View {
    @AppStorage(SettingsConstants.textSizeKey) private var textSize = 13.0
    @AppStorage(SettingsConstants.wrapLinesKey) private var wrapLines: Bool?
    @AppStorage(SettingsConstants.showSidebarKey) private var showSidebar = true
    @AppStorage(SettingsConstants.showAssistantKey) private var showAssistant = true
    @State private var toolState = CommandLineToolService.state
    @State private var toolError: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("Text size") {
                    HStack {
                        Text("\(textSize.formatted()) pt").foregroundStyle(Color.primary)
                        Stepper("Text size", value: $textSize, in: 9...36).labelsHidden()
                    }
                }
                Picker("Wrap lines", selection: $wrapLines) {
                    Text("In Plain Text").tag(Bool?.none)
                    Text("Always").tag(Bool?.some(true))
                    Text("Never").tag(Bool?.some(false))
                }
                Toggle("Show the sidebar in new windows", isOn: $showSidebar)
                Toggle("Show the assistant in new windows", isOn: $showAssistant)
            }
            Section {
                LabeledContent {
                    if toolState == .installed {
                        Button("Remove") { change(CommandLineToolService.remove) }
                    } else {
                        Button("Install") { change(CommandLineToolService.install) }
                            .disabled(toolState != .notInstalled)
                    }
                } label: {
                    Text("Command Line Tool")
                    Text(toolError ?? toolNote)
                }
            }
            if UpdateService.isSupported { UpdateSettings() }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            toolState = CommandLineToolService.state
        }
    }

    private var toolNote: String {
        let path = CommandLineToolService.linkURL.path
        return switch toolState {
        case .notInstalled: "Adds the syntax command, which opens files and folders from Terminal."
        case .installed: "Installed at \(path). Type syntax --help in Terminal to see how to use it."
        case .nameTaken: "Another program is already at \(path)."
        case .folderMissing: "Needs the folder /opt/homebrew/bin, which Homebrew creates."
        }
    }

    private func change(_ action: () throws -> Void) {
        do {
            try action()
            toolError = nil
        } catch {
            toolError = error.localizedDescription
        }
        toolState = CommandLineToolService.state
    }
}
