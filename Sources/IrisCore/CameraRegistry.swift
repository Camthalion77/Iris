import Foundation

public actor CameraRegistry {
    private let cameras: CameraStore
    private let credentials: CameraCredentialStore
    public init(directory: URL) {
        cameras = CameraStore(directory: directory)
        credentials = CameraCredentialStore(directory: directory.appendingPathComponent("credentials", isDirectory: true))
    }
    public func list() async throws -> [CameraConfiguration] {
        try await cameras.load()
    }
    public func add(name: String, device: URL?, stream: URL, login: StoredCameraCredentials) async throws -> CameraConfiguration {
        guard stream.query == nil, stream.fragment == nil else { throw ONVIFClientError.invalidEndpoint }
        let camera = try CameraConfiguration(name: name, deviceEndpoint: device, streamEndpoint: stream)
        try await credentials.save(login, id: camera.id)
        do {
            try await cameras.save(camera)
        } catch {
            try? await credentials.remove(id: camera.id)
            throw error
        }
        return camera
    }
    public func login(id: UUID) async throws -> StoredCameraCredentials {
        guard try await cameras.load().contains(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
        return try await credentials.load(id: id)
    }
    public func remove(id: UUID) async throws {
        try await cameras.remove(id: id)
        try await credentials.remove(id: id)
    }
}
