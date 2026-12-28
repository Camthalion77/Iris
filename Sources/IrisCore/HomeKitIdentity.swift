import Foundation

public struct HomeKitIdentity: Codable, Sendable {
    public let accessoryID: String
    public let setupCode: String
    public let setupID: String

    public static func generate() -> HomeKitIdentity {
        var random = SystemRandomNumberGenerator()
        var bytes = (0..<6).map { _ in UInt8.random(in: 0...255, using: &random) }
        bytes[0] = (bytes[0] & 0xFC) | 0x02
        let identifier = bytes.map { String(format: "%02X", Int($0)) }.joined(separator: ":")
        let forbidden: Set<String> = ["12345678", "87654321"]
        var digits: String
        repeat {
            digits = (0..<8).map { _ in String(Int.random(in: 0...9, using: &random)) }.joined()
        } while forbidden.contains(digits) || Set(digits).count == 1
        let code = String(digits.prefix(3)) + "-" + String(digits.dropFirst(3).prefix(2)) + "-" + String(digits.suffix(3))
        let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let setupID = String((0..<4).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &random)] })
        return HomeKitIdentity(accessoryID: identifier, setupCode: code, setupID: setupID)
    }
}

public actor HomeKitIdentityStore {
    private let directory: URL
    public init(directory: URL) { self.directory = directory }
    public func identity(for cameraID: UUID) throws -> HomeKitIdentity {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = directory.appendingPathComponent(cameraID.uuidString + ".json")
        if FileManager.default.fileExists(atPath: file.path) {
            return try JSONDecoder().decode(HomeKitIdentity.self, from: Data(contentsOf: file))
        }
        let identity = HomeKitIdentity.generate()
        let data = try JSONEncoder().encode(identity)
        let temporary = directory.appendingPathComponent(UUID().uuidString + ".tmp")
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard FileManager.default.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try FileManager.default.moveItem(at: temporary, to: file)
        return identity
    }
}
