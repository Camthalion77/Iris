import Foundation

public struct HAPSRPChallenge {
    public let salt: Data
    public let publicKey: Data
    public init(salt: Data, publicKey: Data) {
        self.salt = salt
        self.publicKey = publicKey
    }
}
public struct HAPSRPProof {
    public let serverProof: Data
    public let sessionKey: Data
    public init(serverProof: Data, sessionKey: Data) {
        self.serverProof = serverProof
        self.sessionKey = sessionKey
    }
}
public protocol HAPSRPProvider: AnyObject {
    func begin(setupCode: String) throws -> HAPSRPChallenge
    func verify(clientPublicKey: Data, clientProof: Data) throws -> HAPSRPProof
}
public final class HAPSRPSession {
    private enum State { case idle, challenged, verified, failed }
    private var state = State.idle
    private let provider: HAPSRPProvider
    public init(provider: HAPSRPProvider) { self.provider = provider }
    public func begin(setupCode: String) throws -> [TLV8Entry] {
        guard state == .idle else { throw HomeKitPairingError.unauthorized }
        state = .failed
        let challenge = try provider.begin(setupCode: setupCode)
        guard challenge.salt.count == 16, challenge.publicKey.count == 384 else { throw HomeKitPairingError.unauthorized }
        state = .challenged
        return [.init(type: 6, value: Data([2])), .init(type: 2, value: challenge.salt), .init(type: 3, value: challenge.publicKey)]
    }
    public func verify(publicKey: Data, proof: Data) throws -> (response: [TLV8Entry], sessionKey: Data) {
        guard state == .challenged else { throw HomeKitPairingError.unauthorized }
        state = .failed
        guard publicKey.count == 384, proof.count == 64 else { throw HomeKitPairingError.unauthorized }
        let result = try provider.verify(clientPublicKey: publicKey, clientProof: proof)
        guard result.serverProof.count == 64, result.sessionKey.count == 64 else { throw HomeKitPairingError.unauthorized }
        state = .verified
        return ([.init(type: 6, value: Data([4])), .init(type: 4, value: result.serverProof)], result.sessionKey)
    }
}
