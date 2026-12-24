import AppKit
import Observation

/// Keeps the app up to date by itself. A new version is put in place when Syntax quits, or when nobody is using the Mac.
@MainActor
@Observable
final class UpdateService {
    static let shared = UpdateService()

    enum State: Equatable {
        case unchecked, checking, upToDate
        case downloading(String), ready(String), failed(String)
    }

    private(set) var state = State.unchecked

    @ObservationIgnored private var app: URL?
    @ObservationIgnored private var readySince = Date.distantFuture
    /// A version that failed its checks is not downloaded again until the next launch, unless the user asks.
    @ObservationIgnored private var refused: String?
    @ObservationIgnored private var isRestarting = false

    static var isSupported: Bool { UpdateDownloadService.requirement != nil }

    private var isAutomatic: Bool { UserDefaults.standard.object(forKey: SettingsConstants.updatesKey) as? Bool ?? true }

    func start() {
        guard Self.isSupported else { return }
        Task {
            while true {
                if isAutomatic { await check(isAsked: false) }
                try? await Task.sleep(for: UpdateConstants.pauseBetweenChecks)
            }
        }
        Task {
            while true {
                try? await Task.sleep(for: UpdateConstants.pauseBetweenAttempts)
                if isAutomatic, app != nil, canRestartUnnoticed { restart() }
            }
        }
    }

    func check(isAsked: Bool = true) async {
        switch state {
        case .checking, .downloading: return
        default: break
        }
        let earlier = state
        state = .checking
        var found: String?
        do {
            let version = try await UpdateDownloadService.latestVersion()
            if earlier == .ready(version) || (version == refused && !isAsked) {
                state = earlier
                return
            }
            guard UpdateDownloadService.isNewer(version, than: UpdateDownloadService.currentVersion) else {
                state = .upToDate
                return
            }
            found = version
            state = .downloading(version)
            let new = try await UpdateDownloadService.download(version)
            discard()
            app = new
            readySince = .now
            state = .ready(version)
        } catch {
            if case .noAnswer? = error as? UpdateError {} else { refused = found }
            // One that is ready stays ready when a later check fails.
            state = app == nil ? .failed(error.localizedDescription) : earlier
        }
    }

    /// The files and windows that are open come back. Unsaved work is asked about, and can call this off.
    func restart() {
        guard app != nil else { return }
        isRestarting = true
        NSApp.terminate(nil)
        // Reached only when the quit was called off.
        isRestarting = false
    }

    /// Called once nothing can stop the app from quitting.
    func finishQuitting() {
        if let app, isAutomatic || isRestarting {
            try? UpdateDownloadService.install(app)
            discard()
        }
        if isRestarting { try? UpdateDownloadService.reopenAfterQuitting() }
    }

    private var canRestartUnnoticed: Bool {
        guard !NSApp.isActive, NSApp.modalWindow == nil, !NSApp.windows.contains(where: { $0.attachedSheet != nil }),
              let anyInput = CGEventType(rawValue: ~0),
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) >= UpdateConstants.idleTime else { return false }
        let documents = NSDocumentController.shared.documents
        guard !documents.contains(where: { $0.isDocumentEdited || $0.hasUnautosavedChanges }) else { return false }
        let conversations = documents.compactMap { ($0 as? TextDocument)?.conversation }
        guard !conversations.contains(where: \.isReplying) else { return false }
        let hasWords = conversations.contains { !$0.messages.isEmpty || !$0.draft.isEmpty }
        return !hasWords || Date.now.timeIntervalSince(readySince) >= UpdateConstants.patience
    }

    private func discard() {
        if let app { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        app = nil
    }
}
