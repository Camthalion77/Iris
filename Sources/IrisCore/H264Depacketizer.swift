import Foundation

public struct H264Depacketizer: Sendable {
    private var fragment: Data?
    private var expected: UInt16 = 0
    private var timestamp: UInt32 = 0
    private var source: UInt32 = 0
    public init() {}
    public mutating func consume(_ packet: RTPPacket) -> [Data] {
        let bytes = Array(packet.payload)
        guard let header = bytes.first, header & 128 == 0 else { fragment = nil; return [] }
        let type = header & 31
        if type != 28 { fragment = nil }
        switch type {
        case 1...23:
            return [packet.payload]
        case 24:
            var offset = 1
            var units: [Data] = []
            while offset < bytes.count {
                guard offset + 2 <= bytes.count else { return [] }
                let length = Int(bytes[offset]) * 256 + Int(bytes[offset + 1])
                offset += 2
                guard length > 0, offset + length <= bytes.count,
                      bytes[offset] & 128 == 0, (1...23).contains(bytes[offset] & 31) else { return [] }
                units.append(Data(bytes[offset..<offset+length]))
                offset += length
            }
            return units
        case 28:
            guard bytes.count > 2 else { fragment = nil; return [] }
            let flags = bytes[1]
            let start = flags & 128 != 0
            let end = flags & 64 != 0
            let nalType = flags & 31
            guard !(start && end), flags & 32 == 0, (1...23).contains(nalType) else { fragment = nil; return [] }
            if start {
                fragment = Data([header & 224 | nalType])
                fragment?.append(contentsOf: bytes.dropFirst(2))
                timestamp = packet.timestamp
                source = packet.ssrc
            } else {
                guard let current = fragment, expected == packet.sequence, timestamp == packet.timestamp,
                      source == packet.ssrc, current.count + bytes.count <= 8_388_608 else { fragment = nil; return [] }
                fragment?.append(contentsOf: bytes.dropFirst(2))
            }
            expected = packet.sequence &+ 1
            if end, let complete = fragment { fragment = nil; return [complete] }
            return []
        default:
            return []
        }
    }
}
