import Foundation

public struct H264RTPPacketizer: Sendable {
    public private(set) var sequence: UInt16
    public let ssrc: UInt32
    public let payloadType: UInt8
    public let maxPayload: Int
    public init(sequence: UInt16, ssrc: UInt32, payloadType: UInt8 = 99, maxPayload: Int = 1200) {
        self.sequence = sequence
        self.ssrc = ssrc
        self.payloadType = payloadType & 127
        self.maxPayload = min(1400, max(64, maxPayload))
    }
    public mutating func packetize(units: [Data], timestamp: UInt32) -> [Data] {
        let valid = units.filter { !$0.isEmpty && $0.count <= 8_388_608 && ($0.first! & 128) == 0 && (1...23).contains($0.first! & 31) }
        var packets: [Data] = []
        for (index, unit) in valid.enumerated() {
            let last = index == valid.count - 1
            if unit.count <= maxPayload {
                packets.append(make(payload: unit, timestamp: timestamp, marker: last))
            } else {
                let bytes = Array(unit)
                let indicator = bytes[0] & 224 | 28
                let type = bytes[0] & 31
                var offset = 1
                while offset < bytes.count {
                    let end = min(bytes.count, offset + maxPayload - 2)
                    let flags: UInt8 = (offset == 1 ? 128 : 0) | (end == bytes.count ? 64 : 0)
                    var payload = Data([indicator, type | flags])
                    payload.append(contentsOf: bytes[offset..<end])
                    packets.append(make(payload: payload, timestamp: timestamp, marker: last && end == bytes.count))
                    offset = end
                }
            }
        }
        return packets
    }
    private mutating func make(payload: Data, timestamp: UInt32, marker: Bool) -> Data {
        func bytes(_ n: UInt32) -> [UInt8] {
            [UInt8(truncatingIfNeeded: n >> 24), UInt8(truncatingIfNeeded: n >> 16), UInt8(truncatingIfNeeded: n >> 8), UInt8(truncatingIfNeeded: n)]
        }
        var data = Data([128, payloadType | (marker ? 128 : 0), UInt8(sequence >> 8), UInt8(truncatingIfNeeded: sequence)])
        data.append(contentsOf: bytes(timestamp))
        data.append(contentsOf: bytes(ssrc))
        data.append(payload)
        sequence = sequence &+ 1
        return data
    }
}
