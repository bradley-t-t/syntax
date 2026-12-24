import SwiftUI

struct AboutView: View {
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private static let copyright = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? ""

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96).accessibilityHidden(true)
            VStack(spacing: 2) {
                Text("Syntax").font(.title.weight(.semibold))
                Text("Version \(Self.version)").foregroundStyle(.secondary).textSelection(.enabled)
            }
            Text("A native text editor for the Mac.")
            HStack(spacing: 18) {
                Link("Source Code", destination: URL(string: "https://github.com/bradley-t-t/syntax")!)
                Link("Releases", destination: URL(string: "https://github.com/bradley-t-t/syntax/releases")!)
                Button("Licenses", action: showLicenses).buttonStyle(.link)
            }
            if !Self.copyright.isEmpty { Text(Self.copyright).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 40)
        .padding(.top, 12)
        .padding(.bottom, 26)
        .frame(width: 340)
    }

    private func showLicenses() {
        guard let url = Bundle.main.url(forResource: "Licenses", withExtension: "txt") else { return }
        SyntaxDocumentController.current?.openFileInNewWindow(at: url)
    }
}
