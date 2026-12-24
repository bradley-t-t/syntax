import Foundation
import Synchronization

/// Shares one amount of memory out over the trees of all open documents. Work never waits for room: the documents not
/// used for longest let go of their trees, and the next request for their color parses them again.
final class HighlightMemoryService: Sendable {
    static let shared = HighlightMemoryService()

    private struct Holding {
        weak var owner: TreeSitterHighlighterService?
        var bytes: Int
        let isBusy: Bool
        let lastUse: Int
    }

    private struct State {
        var holdings: [UUID: Holding] = [:]
        var useCount = 0
    }

    private let state = Mutex(State())

    /// Counts what the document holds, or may need while it is busy.
    func hold(_ bytes: Int, isBusy: Bool, for owner: TreeSitterHighlighterService) {
        let released = state.withLock { state in
            state.useCount += 1
            state.holdings[owner.id] = Holding(owner: owner, bytes: bytes, isBusy: isBusy, lastUse: state.useCount)
            var excess = state.holdings.values.reduce(-HighlightConstants.sharedMemory) { $0 + $1.bytes }
            var released: [TreeSitterHighlighterService?] = []
            let idle = state.holdings.filter { $0.key != owner.id && !$0.value.isBusy && $0.value.bytes > 0 }
            for (id, other) in idle.sorted(by: { $0.value.lastUse < $1.value.lastUse }) where excess > 0 {
                excess -= other.bytes
                state.holdings[id]?.bytes = 0
                released.append(other.owner)
            }
            return released
        }
        for case let other? in released { Task { await other.releaseTrees() } }
    }

    func remove(_ id: UUID) {
        state.withLock { $0.holdings[id] = nil }
    }
}
