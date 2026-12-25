import WebKit

/// The web view settings that keep the Markdown page off the network.
@MainActor
enum PreviewPageService {
    /// The page itself cannot reach this world, and its functions run while page scripts are off.
    static let world = WKContentWorld.world(name: "MarkdownPreview")

    /// Throws when the rule list cannot be built, so no page ever loads without it.
    static func configuration(place: PreviewPlaceService, edits: PageEditService) async throws -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(LocalImageService(), forURLScheme: LocalImageService.scheme)
        configuration.userContentController.add(try await networkBlockList())
        configuration.userContentController.add(PreviewLinkService(), contentWorld: world, name: PreviewLinkService.name)
        configuration.userContentController.add(place, contentWorld: world, name: PreviewPlaceService.name)
        configuration.userContentController.add(edits, contentWorld: world, name: PageEditService.name)
        configuration.userContentController.addUserScript(
            WKUserScript(source: PreviewPageConstants.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
        )
        return configuration
    }

    static func networkBlockList() async throws -> WKContentRuleList {
        let rules = #"[{"trigger": {"url-filter": "^https?:"}, "action": {"type": "block"}}]"#
        guard let store = WKContentRuleListStore.default(),
              let list = try await store.compileContentRuleList(
                  forIdentifier: "MarkdownPreview", encodedContentRuleList: rules
              )
        else { throw CocoaError(.featureUnsupported) }
        return list
    }
}
