import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public actor CameraStore {
    private let directory: URL
    private var file: URL { directory.appendingPathComponent("cameras.json") }
    public init(directory: URL) { self.directory = directory }
    public func load() throws -> [CameraConfiguration] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([CameraConfiguration].self, from: Data(contentsOf: file))
    }
    public func save(_ camera: CameraConfiguration) throws {
        var cameras = try load()
        cameras.removeAll { $0.id == camera.id }
        cameras.append(camera)
        try persist(cameras)
    }
    public func remove(id: UUID) throws {
        try persist(load().filter { $0.id != id })
    }
    private func persist(_ cameras: [CameraConfiguration]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(cameras)
        let temporary = directory.appendingPathComponent(UUID().uuidString)
        let fd = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else { throw POSIXError(.EIO) }
        defer { try? FileManager.default.removeItem(at: temporary) }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
        } catch {
            try? handle.close()
            throw error
        }
        guard rename(temporary.path, file.path) == 0 else { throw POSIXError(.EIO) }
    }
}
