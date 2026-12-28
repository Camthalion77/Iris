import Foundation
import Crypto
import CLibCrypto

public final class HAPSRPServer: HAPSRPProvider {
    private struct Challenge {
        let n: SRPBigNumber
        let v: SRPBigNumber
        let b: SRPBigNumber
        let salt: Data
        let publicKey: Data
    }
    private var challenge: Challenge?
    private var started = false
    public init() {}
    private func hash(_ data: Data) -> Data { Data(SHA512.hash(data: data)) }
    private func random(_ count: Int) -> Data {
        var rng = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: 0...255, using: &rng) })
    }
    public func begin(setupCode: String) throws -> HAPSRPChallenge {
        guard !started else { throw HomeKitPairingError.unauthorized }
        started = true
        let n = try SRPBigNumber.group3072()
        let g = try SRPBigNumber(Data([5]))
        let salt = random(16)
        let x = try SRPBigNumber(hash(salt + hash(Data(("Pair-Setup:" + setupCode).utf8))))
        let v = try g.modExp(x, modulus: n)
        let k = try SRPBigNumber(hash(n.bytes(width: 384) + g.bytes(width: 384)))
        let b = try SRPBigNumber(random(32))
        guard !b.isZero else { throw HomeKitPairingError.unauthorized }
        let gb = try g.modExp(b, modulus: n)
        let kv = try k.modMultiply(v, modulus: n)
        let publicKey = try kv.modAdd(gb, modulus: n).bytes(width: 384)
        challenge = Challenge(n: n, v: v, b: b, salt: salt, publicKey: publicKey)
        return HAPSRPChallenge(salt: salt, publicKey: publicKey)
    }
    public func verify(clientPublicKey: Data, clientProof: Data) throws -> HAPSRPProof {
        guard let c = challenge else { throw HomeKitPairingError.unauthorized }
        challenge = nil
        guard clientPublicKey.count == 384, clientProof.count == 64 else { throw HomeKitPairingError.unauthorized }
        let a = try SRPBigNumber(clientPublicKey)
        guard try !a.modulo(c.n).isZero else { throw HomeKitPairingError.unauthorized }
        let u = try SRPBigNumber(hash(clientPublicKey + c.publicKey))
        guard !u.isZero else { throw HomeKitPairingError.unauthorized }
        let vu = try c.v.modExp(u, modulus: c.n)
        let base = try a.modMultiply(vu, modulus: c.n)
        let secret = try base.modExp(c.b, modulus: c.n)
        let key = try hash(secret.bytes(width: 384))
        let hn = try hash(c.n.bytes(width: 384))
        let hg = hash(Data([5]))
        let xor = Data(zip(hn, hg).map { $0 ^ $1 })
        let expected = hash(xor + hash(Data("Pair-Setup".utf8)) + c.salt + clientPublicKey + c.publicKey + key)
        let valid = expected.withUnsafeBytes { lhs in
            clientProof.withUnsafeBytes { rhs in CRYPTO_memcmp(lhs.baseAddress, rhs.baseAddress, 64) == 0 }
        }
        guard valid else { throw HomeKitPairingError.unauthorized }
        return HAPSRPProof(serverProof: hash(clientPublicKey + expected + key), sessionKey: key)
    }
}
