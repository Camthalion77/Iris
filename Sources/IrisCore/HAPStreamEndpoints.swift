import Foundation

public enum HAPEndpointError: Error { case invalid }
public struct HAPStreamEndpoints {
    public let sessionID: Data
    public let address: String
    public let videoPort: UInt16
    public let audioPort: UInt16
    public let videoCrypto: SRTPConfiguration
    public let audioCrypto: SRTPConfiguration
    private static func field(_ entries: [TLV8Entry], _ type: UInt8) throws -> Data {
        let matches = entries.filter { $0.type == type }
        guard matches.count == 1 else { throw HAPEndpointError.invalid }
        return matches[0].value
    }
    private static func port(_ data: Data) throws -> UInt16 {
        let b = Array(data)
        guard b.count == 2 else { throw HAPEndpointError.invalid }
        let value = UInt16(b[0]) | UInt16(b[1]) << 8
        guard value != 0 else { throw HAPEndpointError.invalid }
        return value
    }
    private static func crypto(_ data: Data) throws -> SRTPConfiguration {
        let entries = try TLV8.decode(data)
        guard try field(entries, 1) == Data([0]) else { throw HAPEndpointError.invalid }
        return try SRTPConfiguration(suite: .aes128CMHMACSHA1_80, masterKey: field(entries, 2), masterSalt: field(entries, 3))
    }
    public static func parse(_ data: Data) throws -> HAPStreamEndpoints {
        let entries = try TLV8.decode(data)
        let session = try field(entries, 1)
        let endpoint = try TLV8.decode(field(entries, 3))
        guard session.count == 16, try field(endpoint, 1) == Data([0]),
              let address = String(data: try field(endpoint, 2), encoding: .utf8) else { throw HAPEndpointError.invalid }
        let parts = address.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4, parts.allSatisfy({ UInt8($0) != nil }) else { throw HAPEndpointError.invalid }
        return try .init(sessionID: session, address: address, videoPort: port(field(endpoint, 3)), audioPort: port(field(endpoint, 4)), videoCrypto: crypto(field(entries, 4)), audioCrypto: crypto(field(entries, 5)))
    }
    public func response(localAddress: String, videoPort: UInt16, audioPort: UInt16, videoSSRC: UInt32, audioSSRC: UInt32, videoCrypto: SRTPConfiguration, audioCrypto: SRTPConfiguration) throws -> Data {
        guard videoPort != 0, audioPort != 0, videoCrypto.suite == .aes128CMHMACSHA1_80, audioCrypto.suite == .aes128CMHMACSHA1_80 else { throw HAPEndpointError.invalid }
        func little(_ n: UInt32, count: Int) -> Data { Data((0..<count).map { UInt8(truncatingIfNeeded: n >> ($0 * 8)) }) }
        func crypto(_ c: SRTPConfiguration) -> Data {
            TLV8.encode([.init(type: 1, value: Data([0])), .init(type: 2, value: c.masterKey), .init(type: 3, value: c.masterSalt)])
        }
        let address = TLV8.encode([.init(type: 1, value: Data([0])), .init(type: 2, value: Data(localAddress.utf8)), .init(type: 3, value: little(UInt32(videoPort), count: 2)), .init(type: 4, value: little(UInt32(audioPort), count: 2))])
        return TLV8.encode([.init(type: 1, value: sessionID), .init(type: 2, value: Data([0])), .init(type: 3, value: address), .init(type: 4, value: crypto(videoCrypto)), .init(type: 5, value: crypto(audioCrypto)), .init(type: 6, value: little(videoSSRC, count: 4)), .init(type: 7, value: little(audioSSRC, count: 4))])
    }
}
