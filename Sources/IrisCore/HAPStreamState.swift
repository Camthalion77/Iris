import Foundation

public enum HAPStreamStateError: Error { case busy, invalidSession, invalidTransition, unsupportedMode }
public actor HAPStreamState {
    public enum Phase: Sendable { case available, prepared, streaming, suspended }
    private var phase: Phase = .available
    private var sessionID: Data?
    private var owner: String?
    private var deadline: UInt64 = 0
    private let modes: [HAPVideoMode]
    public init(modes: [HAPVideoMode]) { self.modes = modes }
    private func expire() {
        if phase == .prepared && DispatchTime.now().uptimeNanoseconds >= deadline { clear() }
    }
    private func clear() {
        phase = .available
        sessionID = nil
        owner = nil
        deadline = 0
    }
    public func status() -> Phase { expire(); return phase }
    public func prepare(sessionID: Data, controller: String) throws {
        expire()
        guard sessionID.count == 16, !controller.isEmpty else { throw HAPStreamStateError.invalidSession }
        guard phase == .available else { throw HAPStreamStateError.busy }
        self.sessionID = sessionID
        owner = controller
        deadline = DispatchTime.now().uptimeNanoseconds + 30_000_000_000
        phase = .prepared
    }
    public func apply(_ selection: HAPStreamSelection, controller: String) throws -> Phase {
        expire()
        guard sessionID == selection.sessionID, owner == controller else { throw HAPStreamStateError.invalidSession }
        switch selection.command {
        case .start:
            guard phase == .prepared else { throw HAPStreamStateError.invalidTransition }
            try validate(selection.video)
            phase = .streaming
        case .suspend:
            guard phase == .streaming else { throw HAPStreamStateError.invalidTransition }
            phase = .suspended
        case .resume:
            guard phase == .suspended else { throw HAPStreamStateError.invalidTransition }
            phase = .streaming
        case .reconfigure:
            guard phase == .streaming else { throw HAPStreamStateError.invalidTransition }
            try validate(selection.video)
        case .end:
            clear()
        }
        return phase
    }
    private func validate(_ video: HAPStreamSelection.Video?) throws {
        guard let video, modes.contains(where: { $0.width == video.width && $0.height == video.height && $0.fps == video.fps }) else { throw HAPStreamStateError.unsupportedMode }
    }
    public func release(sessionID: Data, controller: String) {
        if self.sessionID == sessionID && owner == controller { clear() }
    }
}
