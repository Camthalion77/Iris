import Foundation
import Crypto

public struct HomeKitEphemeralKey: Sendable {
    private let key = Curve25519.KeyAgreement.PrivateKey()
    public init() {}
    public var publicKey: Data { key.publicKey.rawRepresentation }
    public func derive(peerPublicKey: Data, salt: String, info: String) throws -> SymmetricKey {
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peerPublicKey)
        let shared = try key.sharedSecretFromKeyAgreement(with: peer)
        return shared.hkdfDerivedSymmetricKey(using: SHA512.self, salt: Data(salt.utf8), sharedInfo: Data(info.utf8), outputByteCount: 32)
    }
}

public enum HomeKitSessionCrypto {
    public static func nonce(label: String) throws -> ChaChaPoly.Nonce {
        let bytes = Data(label.utf8)
        guard bytes.count == 8 else { throw HomeKitCryptoError.invalidNonce }
        return try ChaChaPoly.Nonce(data: Data(repeating: 0, count: 4) + bytes)
    }
    public static func seal(_ plaintext: Data, key: SymmetricKey, nonce: ChaChaPoly.Nonce, aad: Data = Data()) throws -> Data {
        let box = try ChaChaPoly.seal(plaintext, using: key, nonce: nonce, authenticating: aad)
        return box.ciphertext + box.tag
    }
    public static func open(_ encrypted: Data, key: SymmetricKey, nonce: ChaChaPoly.Nonce, aad: Data = Data()) throws -> Data {
        guard encrypted.count >= 16 else { throw HomeKitCryptoError.invalidCiphertext }
        let box = try ChaChaPoly.SealedBox(nonce: nonce, ciphertext: encrypted.dropLast(16), tag: encrypted.suffix(16))
        return try ChaChaPoly.open(box, using: key, authenticating: aad)
    }
}
public enum HomeKitCryptoError: Error {
    case invalidNonce, invalidCiphertext
}
