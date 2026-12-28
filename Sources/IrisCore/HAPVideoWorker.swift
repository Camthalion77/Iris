import Foundation

public final class HAPVideoWorker: @unchecked Sendable {
    public enum Status: Sendable { case idle, running, stopping, finished, failed }
    private let lock = NSLock()
    private var state: Status = .idle
    private var cancelled = false
    public init() {}
    public func status() -> Status {
        lock.lock(); defer { lock.unlock() }
        return state
    }
    private func shouldStop() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }
    public func start(operation: @escaping @Sendable (@escaping @Sendable () -> Bool) throws -> Void, completion: @escaping @Sendable (Status) -> Void) -> Bool {
        lock.lock()
        guard state == .idle else { lock.unlock(); return false }
        state = .running
        lock.unlock()
        Thread.detachNewThread { [self] in
            var failed = false
            do { try operation { [self] in shouldStop() } }
            catch { failed = true }
            lock.lock()
            state = failed && !cancelled ? .failed : .finished
            let final = state
            lock.unlock()
            completion(final)
        }
        return true
    }
    public func stop() {
        lock.lock(); defer { lock.unlock() }
        if state == .running {
            cancelled = true
            state = .stopping
        }
    }
}
