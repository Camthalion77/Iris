import Foundation

public actor HAPCameraSessionRegistry {
    private struct Entry {
        let owner: String
        let transport: HAPPreparedTransport
        let deadline: UInt64
        var started: Bool
    }
    private var entry: Entry?
    private let endpoint: URL
    private let credentials: StoredCameraCredentials?
    private let session: HAPVideoSession
    private var busy = false
    public init(endpoint: URL, credentials: StoredCameraCredentials?, modes: [HAPVideoMode]) {
        self.endpoint = endpoint
        self.credentials = credentials
        self.session = HAPVideoSession(modes: modes)
    }
    private func expire() {
        if let entry, !entry.started, DispatchTime.now().uptimeNanoseconds >= entry.deadline { self.entry = nil }
    }
    public func setup(_ data: Data, controller: String, peer: String, localAddress: String) async throws -> Data {
        guard !busy else { throw HAPStreamStateError.busy }
        busy = true
        defer { busy = false }
        expire()
        if entry?.started == true, await session.status() == .available { entry = nil }
        guard entry == nil else { throw HAPStreamStateError.busy }
        let endpoints = try HAPStreamEndpoints.parse(data)
        let transport = try HAPCameraController.prepare(endpoints, authenticatedPeer: peer, localAddress: localAddress)
        try await session.prepare(sessionID: endpoints.sessionID, controller: controller)
        entry = Entry(owner: controller, transport: transport, deadline: DispatchTime.now().uptimeNanoseconds + 30_000_000_000, started: false)
        return transport.response
    }
    public func response(controller: String) -> Data? {
        expire()
        guard let entry, entry.owner == controller else { return nil }
        return entry.transport.response
    }
    public func select(_ selection: HAPStreamSelection, controller: String) async throws {
        guard !busy else { throw HAPStreamStateError.busy }
        busy = true
        defer { busy = false }
        expire()
        guard var current = entry, current.owner == controller, current.transport.sessionID == selection.sessionID else { throw HAPStreamStateError.invalidSession }
        switch selection.command {
        case .start:
            guard !current.started else { throw HAPStreamStateError.invalidTransition }
            let operation = try HAPVideoOperation.make(transport: current.transport, selection: selection, endpoint: endpoint, credentials: credentials)
            try await session.command(selection, controller: controller, operation: operation)
            current.started = true
            entry = current
        case .end:
            try await session.command(selection, controller: controller)
            entry = nil
        default:
            throw HAPStreamStateError.unsupportedMode
        }
    }
}
