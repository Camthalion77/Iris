import Foundation

public enum MDNSPacketError: Error { case invalidName, invalidAddress, oversized }
public enum MDNSPacket {
    private static func u16(_ n: UInt16) -> Data { Data([UInt8(n >> 8), UInt8(truncatingIfNeeded: n)]) }
    private static func u32(_ n: UInt32) -> Data { u16(UInt16(n >> 16)) + u16(UInt16(truncatingIfNeeded: n)) }
    private static func name(_ labels: [String]) throws -> Data {
        var result = Data()
        for label in labels {
            let bytes = Data(label.utf8)
            guard (1...63).contains(bytes.count) else { throw MDNSPacketError.invalidName }
            result.append(UInt8(bytes.count))
            result.append(bytes)
        }
        result.append(0)
        guard result.count <= 255 else { throw MDNSPacketError.invalidName }
        return result
    }
    private static func record(_ owner: [String], type: UInt16, unique: Bool, ttl: UInt32, data: Data) throws -> Data {
        guard data.count <= 65535 else { throw MDNSPacketError.oversized }
        return try name(owner) + u16(type) + u16(unique ? 0x8001 : 1) + u32(ttl) + u16(UInt16(data.count)) + data
    }
    public static func announcement(_ service: HAPAdvertisement, hostname: String, ipv4: String, goodbye: Bool = false) throws -> Data {
        let kind = ["_hap", "_tcp", "local"]
        let instance = [service.name] + kind
        let host = [hostname, "local"]
        let octets = ipv4.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
        guard octets.count == 4, ipv4.split(separator: ".", omittingEmptySubsequences: false).count == 4 else { throw MDNSPacketError.invalidAddress }
        let sharedTTL: UInt32 = goodbye ? 0 : 4500
        let uniqueTTL: UInt32 = goodbye ? 0 : 120
        var result = u16(0) + u16(0x8400) + u16(0) + u16(4) + u16(0) + u16(0)
        result += try record(kind, type: 12, unique: false, ttl: sharedTTL, data: name(instance))
        result += try record(instance, type: 33, unique: true, ttl: uniqueTTL, data: u16(0) + u16(0) + u16(service.port) + name(host))
        result += try record(instance, type: 16, unique: true, ttl: sharedTTL, data: service.txtData())
        result += try record(host, type: 1, unique: true, ttl: uniqueTTL, data: Data(octets))
        guard result.count <= 1400 else { throw MDNSPacketError.oversized }
        return result
    }
}
