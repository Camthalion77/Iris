import Foundation

public enum HAPPairSetupMessage {
    case start
    case proof(publicKey: Data, proof: Data)
    case exchange(encrypted: Data)

    public static func parse(_ data: Data) throws -> HAPPairSetupMessage {
        let entries = try TLV8.decode(data)
        func field(_ type: UInt8) throws -> Data {
            let matches = entries.filter { $0.type == type }
            guard matches.count == 1 else { throw HomeKitPairingError.unauthorized }
            return matches[0].value
        }
        let state = try field(6)
        switch state {
        case Data([1]):
            guard try field(0) == Data([0]) else { throw HomeKitPairingError.unauthorized }
            return .start
        case Data([3]):
            let key = try field(3)
            let proof = try field(4)
            guard key.count == 384, proof.count == 64 else { throw HomeKitPairingError.unauthorized }
            return .proof(publicKey: key, proof: proof)
        case Data([5]):
            let encrypted = try field(5)
            guard encrypted.count >= 16, encrypted.count <= 4096 else { throw HomeKitPairingError.unauthorized }
            return .exchange(encrypted: encrypted)
        default:
            throw HomeKitPairingError.unauthorized
        }
    }
}
