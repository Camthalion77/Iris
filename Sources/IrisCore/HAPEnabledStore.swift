import Foundation

public struct HAPEnabledCamera: Codable, Sendable {
    public let id: UUID
    public let ipv4: String
    public init(id: UUID, ipv4: String) {
        self.id = id
        self.ipv4 = ipv4
    }
}
public actor HAPEnabledStore {
    private let file: URL
    public init(directory: URL) {
        file = directory.appendingPathComponent("enabled.json")
    }
    public func list() throws -> [HAPEnabledCamera] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([HAPEnabledCamera].self, from: Data(contentsOf: file))
    }
    public func enable(_ camera: HAPEnabledCamera) throws {
        var entries = try list()
        entries.removeAll { $0.id == camera.id }
        entries.append(camera)
        try save(entries)
    }
    public func disable(id: UUID) throws {
        try save(list().filter { $0.id != id })
    }
    private func save(_ entries: [HAPEnabledCamera]) throws {
        let directory = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(entries).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
