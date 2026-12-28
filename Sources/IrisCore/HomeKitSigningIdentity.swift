import Foundation
import Crypto

public struct HomeKitSigningIdentity: Sendable {
    private let key: Curve25519.Signing.PrivateKey
    public var publicKey: Data { key.publicKey.rawRepresentation }
    public init() { key = Curve25519.Signing.PrivateKey() }
    public init(rawRepresentation: Data) throws {
        key = try Curve25519.Signing.PrivateKey(rawRepresentation: rawRepresentation)
    }
    public func signature(for message: Data) throws -> Data {
        try key.signature(for: message)
    }
    public static func verify(signature: Data, message: Data, publicKey: Data) -> Bool {
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey) else { return false }
        return key.isValidSignature(signature, for: message)
    }
    public static func loadOrCreate(at file: URL) throws -> HomeKitSigningIdentity {
        if FileManager.default.fileExists(atPath: file.path) {
            return try HomeKitSigningIdentity(rawRepresentation: Data(contentsOf: file))
        }
        let identity = HomeKitSigningIdentity()
        let directory = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let temporary = directory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard FileManager.default.createFile(atPath: temporary.path, contents: identity.key.rawRepresentation, attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.moveItem(at: temporary, to: file)
        return identity
    }
}
