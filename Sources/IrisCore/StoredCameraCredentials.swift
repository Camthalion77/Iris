import Foundation

public struct StoredCameraCredentials: Codable, Sendable {
    public let username: String
    public let password: String
    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }
}
public actor CameraCredentialStore {
    private let directory: URL
    public init(directory: URL) { self.directory = directory }
    private func file(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".json")
    }
    public func save(_ credentials: StoredCameraCredentials, id: UUID) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let temporary = directory.appendingPathComponent(UUID().uuidString)
        guard fm.createFile(atPath: temporary.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
        defer { try? fm.removeItem(at: temporary) }
        try JSONEncoder().encode(credentials).write(to: temporary)
        let target = file(id)
        if fm.fileExists(atPath: target.path) {
            _ = try fm.replaceItemAt(target, withItemAt: temporary)
        } else {
            try fm.moveItem(at: temporary, to: target)
        }
    }
    public func load(id: UUID) throws -> StoredCameraCredentials {
        try JSONDecoder().decode(StoredCameraCredentials.self, from: Data(contentsOf: file(id)))
    }
    public func remove(id: UUID) throws {
        let target = file(id)
        if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
    }
}
