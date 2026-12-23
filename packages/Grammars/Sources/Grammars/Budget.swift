import Dispatch

/// The time one piece of work may take. The parser and the queries ask it every few microseconds and stop once it
/// is spent, or once the work is no longer wanted.
public final class Budget {
    public enum Excess: Error {
        case time, memory, interrupted
    }

    private let deadline: DispatchTime
    private let isInterrupted: () -> Bool
    private(set) var excess: Excess?

    public init(seconds: Double, isInterrupted: @escaping () -> Bool) {
        deadline = .now() + seconds
        self.isInterrupted = isInterrupted
    }

    public var remainingSeconds: Double {
        let now = DispatchTime.now()
        return now < deadline ? Double(deadline.uptimeNanoseconds - now.uptimeNanoseconds) / 1e9 : 0
    }

    public func check() throws {
        if isSpent, let excess { throw excess }
    }

    var isSpent: Bool {
        if excess == nil {
            if isInterrupted() {
                excess = .interrupted
            } else if DispatchTime.now() > deadline {
                excess = .time
            }
        }
        return excess != nil
    }

    var payload: UnsafeMutableRawPointer { Unmanaged.passUnretained(self).toOpaque() }

    static func from(_ payload: UnsafeMutableRawPointer) -> Budget {
        Unmanaged.fromOpaque(payload).takeUnretainedValue()
    }
}
