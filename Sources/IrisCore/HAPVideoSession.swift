import Foundation

public actor HAPVideoSession {
    public typealias Operation = @Sendable (@escaping @Sendable () -> Bool) throws -> Void
    private let state: HAPStreamState
    private var worker: HAPVideoWorker?
    private var generation: UUID?
    public init(modes: [HAPVideoMode]) { state = HAPStreamState(modes: modes) }
    public func prepare(sessionID: Data, controller: String) async throws {
        guard worker == nil else { throw HAPStreamStateError.busy }
        try await state.prepare(sessionID: sessionID, controller: controller)
    }
    public func command(_ selection: HAPStreamSelection, controller: String, operation: Operation? = nil) async throws {
        switch selection.command {
        case .start:
            guard worker == nil, let operation else { throw HAPStreamStateError.invalidTransition }
            _ = try await state.apply(selection, controller: controller)
            let current = HAPVideoWorker()
            let token = UUID()
            worker = current
            generation = token
            let id = selection.sessionID
            let started = current.start(operation: operation) { [weak self] _ in
                Task { await self?.completed(token: token, sessionID: id, controller: controller) }
            }
            if !started {
                worker = nil
                generation = nil
                await state.release(sessionID: id, controller: controller)
                throw HAPStreamStateError.invalidTransition
            }
        case .end:
            _ = try await state.apply(selection, controller: controller)
            worker?.stop()
        case .suspend, .resume, .reconfigure:
            // Do not acknowledge commands that the current pipeline cannot execute.
            throw HAPStreamStateError.unsupportedMode
        }
    }
    private func completed(token: UUID, sessionID: Data, controller: String) async {
        guard generation == token else { return }
        await state.release(sessionID: sessionID, controller: controller)
        worker = nil
        generation = nil
    }
    public func status() async -> HAPStreamState.Phase { await state.status() }
}
