import Foundation
import Synchronization

/// Runs one highlighter's work in order, on a thread with a stack deep enough for the parser. The thread lasts
/// as long as there is work, so a stack that grew is given back.
final class HighlightExecutorService: SerialExecutor {
    private struct Queue {
        var jobs: [UnownedJob] = []
        var isRunning = false
    }

    private let queue = Mutex(Queue())

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        let needsThread = queue.withLock { queue in
            queue.jobs.append(job)
            defer { queue.isRunning = true }
            return !queue.isRunning
        }
        guard needsThread else { return }
        let thread = Thread { [self] in run() }
        thread.name = "Highlighting"
        thread.stackSize = HighlightConstants.stackSize
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    private func run() {
        while let job = next() {
            autoreleasepool { job.runSynchronously(on: asUnownedSerialExecutor()) }
        }
    }

    private func next() -> UnownedJob? {
        queue.withLock { queue in
            guard !queue.jobs.isEmpty else {
                queue.isRunning = false
                return nil
            }
            return queue.jobs.removeFirst()
        }
    }
}
