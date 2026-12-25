import SwiftUI

/// The mark of an AI service, in the color of the text beside it.
struct ServiceLogo: View {
    let provider: AssistantProvider
    var size = 16.0

    var body: some View {
        Group {
            if NSImage(named: provider.id) != nil {
                Image(provider.id).resizable().scaledToFit()
            } else {
                Image(systemName: "server.rack")
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
