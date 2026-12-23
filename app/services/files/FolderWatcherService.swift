import CoreServices
import Foundation

/// Reports the folders whose contents changed at or below a path, until it is released.
final class FolderWatcherService: Sendable {
    let changes: AsyncStream<[FolderChange]>
    private let relay: Relay
    private nonisolated(unsafe) let stream: FSEventStreamRef?

    init(path: String) {
        let (changes, continuation) = AsyncStream.makeStream(of: [FolderChange].self)
        self.changes = changes
        relay = Relay(continuation: continuation)
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passRetained(relay).toOpaque(),
            retain: nil,
            release: { Unmanaged<Relay>.fromOpaque($0!).release() },
            copyDescription: nil
        )
        stream = FSEventStreamCreate(
            nil,
            { _, info, count, paths, flags, _ in
                let paths = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
                let rescan = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)
                let changes = (0..<count).map { position in
                    var path = String(cString: paths[position])
                    if path.count > 1, path.hasSuffix("/") { path.removeLast() }
                    return FolderChange(path: path, isRecursive: flags[position] & rescan != 0)
                }
                Unmanaged<Relay>.fromOpaque(info!).takeUnretainedValue().continuation.yield(changes)
            },
            &context,
            [path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.2,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagWatchRoot)
        )
        if let stream {
            FSEventStreamSetDispatchQueue(stream, DispatchQueue(label: "com.taylorurl.Syntax.folder-watcher"))
            FSEventStreamStart(stream)
        }
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
        relay.continuation.finish()
    }

    private final class Relay: Sendable {
        let continuation: AsyncStream<[FolderChange]>.Continuation

        init(continuation: AsyncStream<[FolderChange]>.Continuation) {
            self.continuation = continuation
        }
    }
}
