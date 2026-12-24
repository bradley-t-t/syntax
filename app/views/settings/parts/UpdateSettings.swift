import SwiftUI

struct UpdateSettings: View {
    @AppStorage(SettingsConstants.updatesKey) private var installsUpdates = true
    private let updates = UpdateService.shared

    var body: some View {
        Section {
            Toggle(isOn: $installsUpdates) {
                Text("Install updates automatically")
                Text("A new version goes in when you quit Syntax, or while you are away from the Mac.")
            }
            LabeledContent {
                if case .ready = updates.state {
                    Button("Restart Now") { updates.restart() }
                } else {
                    Button("Check Now") { Task { await updates.check() } }.disabled(isBusy)
                }
            } label: {
                Text("Version \(UpdateDownloadService.currentVersion)")
                Text(note)
            }
        }
    }

    private var isBusy: Bool {
        switch updates.state {
        case .checking, .downloading: true
        default: false
        }
    }

    private var note: String {
        switch updates.state {
        case .unchecked: "Not checked yet."
        case .checking: "Checking…"
        case .upToDate: "This is the newest version."
        case .downloading(let version): "Downloading version \(version)…"
        case .ready(let version): "Version \(version) is ready."
        case .failed(let reason): reason
        }
    }
}
