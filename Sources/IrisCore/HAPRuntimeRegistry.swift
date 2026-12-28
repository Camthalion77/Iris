import Foundation

public actor HAPRuntimeRegistry {
    private let directory: URL
    private let identities: HomeKitIdentityStore
    private var runtimes: [UUID: HAPCameraRuntime] = [:]
    private var ports: [UUID: UInt16] = [:]
    private var pending: Set<UUID> = []
    public init(directory: URL) {
        self.directory = directory
        identities = HomeKitIdentityStore(directory: directory.appendingPathComponent("identities"))
    }
    public func enable(camera: CameraConfiguration, credentials: StoredCameraCredentials?, ipv4: String, port requestedPort: UInt16? = nil, modes: [HAPVideoMode], profile: UInt8, level: UInt8, audio: Data) async throws -> HomeKitIdentity {
        guard let port = requestedPort ?? (UInt16(51826)...UInt16(51925)).first(where: { !ports.values.contains($0) }) else { throw HAPStreamStateError.busy }
        guard runtimes[camera.id] == nil, !pending.contains(camera.id), !ports.values.contains(port), port >= 1024,
              let video = HAPCameraCapabilities.video(modes: modes, profile: profile, level: level) else { throw HAPStreamStateError.busy }
        pending.insert(camera.id)
        ports[camera.id] = port
        defer { pending.remove(camera.id); if runtimes[camera.id] == nil { ports.removeValue(forKey: camera.id) } }
        let identity = try await HAPCameraIdentity.load(camera: camera, directory: directory, store: identities)
        let store = HomeKitPairingStore(file: identity.pairingFile)
        let paired = try await !store.list().isEmpty
        let registry = HAPCameraSessionRegistry(endpoint: camera.streamEndpoint, credentials: credentials, modes: modes)
        let runtime = HAPCameraRuntime()
        guard runtime.start(identity: identity, port: port, ipv4: ipv4, paired: paired, camera: HAPCameraService(video: video, audio: audio), registry: registry) else { throw HAPStreamStateError.busy }
        runtimes[camera.id] = runtime
        return identity.identity
    }
    public func pairingInfo(id: UUID) async throws -> (code: String, paired: Bool, payload: String?)? {
        guard runtimes[id] != nil else { return nil }
        let identity = try await identities.identity(for: id)
        let store = HomeKitPairingStore(file: directory.appendingPathComponent(id.uuidString).appendingPathComponent("pairings.json"))
        let paired = try await !store.list().isEmpty
        return (identity.setupCode, paired, paired ? nil : HAPSetupPayload.uri(identity: identity))
    }
    public func status(id: UUID) -> (ready: Bool, failed: Bool)? { runtimes[id]?.status() }
    public func stop(id: UUID) {
        runtimes[id]?.stop()
        // Retain the runtime and port until shutdown completion is implemented.
    }
}
