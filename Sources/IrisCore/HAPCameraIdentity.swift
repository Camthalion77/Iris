import Foundation
import Crypto

public struct HAPCameraIdentity: Sendable {
    public let identity: HomeKitIdentity
    public let signingKey: URL
    public let pairingFile: URL
    public let accessory: HAPAccessory
    public var setupHash: String {
        Data(SHA512.hash(data: Data((identity.setupID + identity.accessoryID).utf8)).prefix(4)).base64EncodedString()
    }
    public static func load(camera: CameraConfiguration, directory: URL, store: HomeKitIdentityStore) async throws -> Self {
        let identity = try await store.identity(for: camera.id)
        let folder = directory.appendingPathComponent(camera.id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let signingKey = folder.appendingPathComponent("signing.key")
        _ = try HomeKitSigningIdentity.loadOrCreate(at: signingKey)
        return Self(identity: identity, signingKey: signingKey, pairingFile: folder.appendingPathComponent("pairings.json"), accessory: HAPAccessory(name: camera.name, model: "Iris Camera", serial: camera.id.uuidString))
    }
    public func advertisement(port: UInt16, paired: Bool) -> HAPAdvertisement {
        HAPAdvertisement(name: accessory.name, accessoryID: identity.accessoryID, port: port, paired: paired, setupHash: setupHash)
    }
}
