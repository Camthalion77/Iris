import Foundation
import Crypto

public final class HAPControlChannel {
    private let readKey: SymmetricKey
    private let writeKey: SymmetricKey
    private var readCounter: UInt64 = 0
    private var writeCounter: UInt64 = 0
    private var buffer = Data()
    private var failed = false
    public init(readKey: SymmetricKey, writeKey: SymmetricKey) {
        self.readKey = readKey
        self.writeKey = writeKey
    }
    private func nonce(_ counter: UInt64) throws -> ChaChaPoly.Nonce {
        var value = counter.littleEndian
        return try ChaChaPoly.Nonce(data: Data(repeating: 0, count: 4) + withUnsafeBytes(of: &value) { Data($0) })
    }
    public func encode(_ plaintext: Data) throws -> Data {
        guard !failed else { throw HomeKitCryptoError.invalidCiphertext }
        var result = Data()
        do {
            var offset = 0
            while offset < plaintext.count {
                guard writeCounter < UInt64.max else { throw HomeKitCryptoError.invalidNonce }
                let length = min(1024, plaintext.count - offset)
                let header = Data([UInt8(truncatingIfNeeded: length), UInt8(length >> 8)])
                let chunk = Data(plaintext.dropFirst(offset).prefix(length))
                result.append(header)
                result.append(try HomeKitSessionCrypto.seal(chunk, key: writeKey, nonce: nonce(writeCounter), aad: header))
                writeCounter += 1
                offset += length
            }
            return result
        } catch { failed = true; throw error }
    }
    public func receive(_ data: Data) throws -> Data {
        guard !failed else { throw HomeKitCryptoError.invalidCiphertext }
        do {
            guard data.count <= 1_048_576 - buffer.count else { throw HomeKitCryptoError.invalidCiphertext }
            buffer.append(data)
            var result = Data()
            while buffer.count >= 2 {
                let header = Data(buffer.prefix(2))
                let length = Int(header[0]) | Int(header[1]) << 8
                guard length <= 1024, readCounter < UInt64.max else { throw HomeKitCryptoError.invalidCiphertext }
                guard buffer.count >= length + 18 else { break }
                let encrypted = Data(buffer.dropFirst(2).prefix(length + 16))
                result.append(try HomeKitSessionCrypto.open(encrypted, key: readKey, nonce: nonce(readCounter), aad: header))
                readCounter += 1
                buffer = Data(buffer.dropFirst(length + 18))
            }
            return result
        } catch { failed = true; buffer.removeAll(); throw error }
    }
}
