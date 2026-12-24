import Foundation

/// Reports changes to a file or a folder. File coordination says nothing about what command line tools do.
@MainActor
final class DocumentFileWatcherService {
    private let source: any DispatchSourceFileSystemObject

    /// Nil when nothing is at `url`.
    convenience init?(url: URL, events: DispatchSource.FileSystemEvent, onChange: @escaping @MainActor () -> Void) {
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        self.init(descriptor: descriptor, events: events, onChange: onChange)
    }

    /// Closes the descriptor when it stops.
    init(descriptor: Int32, events: DispatchSource.FileSystemEvent, onChange: @escaping @MainActor () -> Void) {
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: events, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { onChange() } }
        source.setCancelHandler { close(descriptor) }
        source.activate()
    }

    isolated deinit {
        source.cancel()
    }
}
