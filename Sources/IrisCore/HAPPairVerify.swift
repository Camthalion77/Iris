import Foundation
import Crypto

public final class HAPPairVerify {
    private let identity: HomeKitSigningIdentity
    private let accessoryID: String
    private let ephemeral = HomeKitEphemeralKey()
    private var peer: Data?
    private var encryptionKey: SymmetricKey?
    private var finished = false
    public init(identity: HomeKitSigningIdentity, accessoryID: String) {
        self.identity = identity
        self.accessoryID = accessoryID
    }
    public func begin(peerPublicKey: Data) throws -> [TLV8Entry] {
        guard peer == nil, !finished else { throw HomeKitPairingError.unauthorized }
        let key = try ephemeral.derive(peerPublicKey: peerPublicKey, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info")
        let identifier = Data(accessoryID.utf8)
        let signature = try identity.signature(for: ephemeral.publicKey + identifier + peerPublicKey)
        let inner = TLV8.encode([.init(type: 1, value: identifier), .init(type: 10, value: signature)])
        let encrypted = try HomeKitSessionCrypto.seal(inner, key: key, nonce: HomeKitSessionCrypto.nonce(label: "PV-Msg02"))
        peer = peerPublicKey
        encryptionKey = key
        return [.init(type: 6, value: Data([2])), .init(type: 3, value: ephemeral.publicKey), .init(type: 5, value: encrypted)]
    }
    public func finish(encrypted: Data, controllers: [HomeKitController]) throws -> (String, HAPControlChannel) {
        guard !finished, let peer, let encryptionKey else { throw HomeKitPairingError.unauthorized }
        finished = true
        self.encryptionKey = nil
        let plain = try HomeKitSessionCrypto.open(encrypted, key: encryptionKey, nonce: HomeKitSessionCrypto.nonce(label: "PV-Msg03"))
        let fields = try TLV8.decode(plain)
        let ids = fields.filter { $0.type == 1 }
        let signatures = fields.filter { $0.type == 10 }
        guard ids.count == 1, signatures.count == 1,
              let identifier = String(data: ids[0].value, encoding: .utf8),
              let controller = controllers.first(where: { $0.identifier == identifier }),
              HomeKitSigningIdentity.verify(signature: signatures[0].value, message: peer + ids[0].value + ephemeral.publicKey, publicKey: controller.publicKey)
        else { throw HomeKitPairingError.unauthorized }
        let read = try ephemeral.derive(peerPublicKey: peer, salt: "Control-Salt", info: "Control-Write-Encryption-Key")
        let write = try ephemeral.derive(peerPublicKey: peer, salt: "Control-Salt", info: "Control-Read-Encryption-Key")
        return (identifier, HAPControlChannel(readKey: read, writeKey: write))
    }
}
