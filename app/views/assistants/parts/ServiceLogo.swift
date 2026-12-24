import SwiftUI

/// The mark of an AI service, in the color of the text beside it.
struct ServiceLogo: View {
    let provider: AssistantProvider

    var body: some View {
        Group {
            if NSImage(named: provider.id) != nil {
                Image(provider.id).resizable().scaledToFit()
            } else {
                Image(systemName: "server.rack")
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}
