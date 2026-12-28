import Foundation

public enum SRTPCryptoSuite: UInt8, Sendable {
    case aes128CMHMACSHA1_80 = 0
    case aes256CMHMACSHA1_80 = 1
    public var keyLength: Int {
        switch self {
        case .aes128CMHMACSHA1_80: return 16
        case .aes256CMHMACSHA1_80: return 32
        }
    }
    public var saltLength: Int { 14 }
    public var authenticationTagLength: Int { 10 }
}

public enum SRTPConfigurationError: Error {
    case invalidKeyLength, invalidSaltLength
}

public struct SRTPConfiguration: Sendable {
    public let suite: SRTPCryptoSuite
    let masterKey: Data
    let masterSalt: Data
    public init(suite: SRTPCryptoSuite, masterKey: Data, masterSalt: Data) throws {
        guard masterKey.count == suite.keyLength else { throw SRTPConfigurationError.invalidKeyLength }
        guard masterSalt.count == suite.saltLength else { throw SRTPConfigurationError.invalidSaltLength }
        self.suite = suite
        self.masterKey = masterKey
        self.masterSalt = masterSalt
    }
}

public protocol SRTPOutboundContext: AnyObject {
    func protectRTP(_ packet: Data) throws -> Data
    func protectRTCP(_ packet: Data) throws -> Data
}
