import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // The first document controller created becomes the shared one.
    private lazy var documents = SyntaxDocumentController()
    // NSApplication holds its services provider weakly.
    private lazy var services = ServicesProviderService(opener: documents)

    func applicationWillFinishLaunching(_ notification: Notification) {
        keepWindowsAfterQuitting()
        ThemeService.shared.applyMode()
        documents.prepareToReopenWindows()
        let copies = FileReplacementService.abandonedCopies()
        Task { await FileReplacementService.keepAbandoned(copies) }
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowsWereRestored), name: NSApplication.didFinishRestoringWindowsNotification, object: nil
        )
        NSApp.mainMenu = MainMenu.make()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = services
        receiveOpenRequests()
        UpdateService.shared.start()
    }

    /// Called on whichever thread finished restoring.
    @objc private nonisolated func windowsWereRestored(_ notification: Notification) {
        Task { @MainActor in documents.reopenWindows() }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { !documents.hasWindowsToReopen }

    func applicationWillTerminate(_ notification: Notification) {
        OpenChatService.saveAll()
        OpenWindows.forget()
        UpdateService.shared.finishQuitting()
    }

    /// Files changed on a volume that sends no change notices are noticed here.
    func applicationDidBecomeActive(_ notification: Notification) {
        for document in documents.documents { (document as? TextDocument)?.checkForDiskChange() }
    }

    /// Given files and a folder in one request, AppKit passes on only the folder. Taken from the event, all of them open.
    /// AppKit keeps the request that launches the app, because restoring windows depends on it.
    private func receiveOpenRequests() {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(openDocuments(_:reply:)),
            forEventClass: AEEventClass(kCoreEventClass), andEventID: AEEventID(kAEOpenDocuments)
        )
    }

    @objc private func openDocuments(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let items = event.paramDescriptor(forKeyword: keyDirectObject)?.coerce(toDescriptorType: DescType(typeAEList)),
              items.numberOfItems > 0 else { return }
        let urls = (1...items.numberOfItems).compactMap { items.atIndex($0)?.fileURLValue }
        application(NSApp, open: urls)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.isFileURL {
                documents.openFile(at: url, asPreview: false)
            } else if let request = OpenRequestService.request(from: url) {
                if let position = request.position {
                    documents.openFile(at: request.fileURL, movingTo: position)
                } else {
                    documents.openFile(at: request.fileURL, asPreview: false)
                }
            }
        }
    }

    /// Stopped first, so a quit held up by unsaved work raises none of macOS's questions about file types.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        DefaultEditorService.shared.stop()
        return .terminateNow
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    /// macOS closes every window on quitting unless this is set. Set for this app only, and once, so a later choice stays.
    private func keepWindowsAfterQuitting() {
        let key = "NSQuitAlwaysKeepsWindows"
        let domain = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain(forName:))
        if domain?[key] == nil { UserDefaults.standard.set(true, forKey: key) }
    }

    @objc func showAbout(_ sender: Any?) {
        AboutWindowController.shared.showWindow(sender)
    }

    @objc func checkForUpdates(_ sender: Any?) {
        SettingsWindowController.shared.show(.general)
        Task { await UpdateService.shared.check() }
    }

    @objc func showSettings(_ sender: Any?) {
        SettingsWindowController.shared.showWindow(sender)
    }

    /// Shows how to make Syntax the default editor. macOS asks about each file type, so nothing changes from the menu.
    @objc func showDefaultEditorSettings(_ sender: Any?) {
        SettingsWindowController.shared.show(.defaultEditor)
    }
}
