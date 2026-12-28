import Foundation
import Crypto

public final class HAPPairSetupExchange {
    private let sessionKey: SymmetricKey
    private let identity: HomeKitSigningIdentity
    private let accessoryID: String
    private var used = false
    public init(sessionKey: Data, identity: HomeKitSigningIdentity, accessoryID: String) throws {
        guard sessionKey.count == 64 else { throw HomeKitPairingError.unauthorized }
        self.sessionKey = SymmetricKey(data: sessionKey)
        self.identity = identity
        self.accessoryID = accessoryID
    }
    private func derive(salt: String, info: String) -> SymmetricKey {
        HKDF<SHA512>.deriveKey(inputKeyMaterial: sessionKey, salt: Data(salt.utf8), info: Data(info.utf8), outputByteCount: 32)
    }
    private func bytes(_ key: SymmetricKey) -> Data { key.withUnsafeBytes { Data($0) } }
    public func exchange(_ encrypted: Data) throws -> (controller: HomeKitController, response: [TLV8Entry]) {
        guard !used else { throw HomeKitPairingError.unauthorized }
        used = true
        let encryption = derive(salt: "Pair-Setup-Encrypt-Salt", info: "Pair-Setup-Encrypt-Info")
        let plain = try HomeKitSessionCrypto.open(encrypted, key: encryption, nonce: HomeKitSessionCrypto.nonce(label: "PS-Msg05"))
        let fields = try TLV8.decode(plain)
        func field(_ type: UInt8) throws -> Data {
            let matches = fields.filter { $0.type == type }
            guard matches.count == 1 else { throw HomeKitPairingError.unauthorized }
            return matches[0].value
        }
        let id = try field(1)
        let publicKey = try field(3)
        let signature = try field(10)
        guard (1...64).contains(id.count), publicKey.count == 32, signature.count == 64,
              let identifier = String(data: id, encoding: .utf8) else { throw HomeKitPairingError.unauthorized }
        let controllerX = bytes(derive(salt: "Pair-Setup-Controller-Sign-Salt", info: "Pair-Setup-Controller-Sign-Info"))
        guard HomeKitSigningIdentity.verify(signature: signature, message: controllerX + id + publicKey, publicKey: publicKey) else { throw HomeKitPairingError.unauthorized }
        let accessoryX = bytes(derive(salt: "Pair-Setup-Accessory-Sign-Salt", info: "Pair-Setup-Accessory-Sign-Info"))
        let accessory = Data(accessoryID.utf8)
        let proof = try identity.signature(for: accessoryX + accessory + identity.publicKey)
        let response = TLV8.encode([.init(type: 1, value: accessory), .init(type: 3, value: identity.publicKey), .init(type: 10, value: proof)])
        let sealed = try HomeKitSessionCrypto.seal(response, key: encryption, nonce: HomeKitSessionCrypto.nonce(label: "PS-Msg06"))
        return (.init(identifier: identifier, publicKey: publicKey, administrator: true), [.init(type: 6, value: Data([6])), .init(type: 5, value: sealed)])
    }
}
