import Foundation

public struct RTPPacket: Sendable {
    public let marker: Bool
    public let payloadType: UInt8
    public let sequence: UInt16
    public let timestamp: UInt32
    public let ssrc: UInt32
    public let payload: Data
    public static func parse(_ data: Data) -> RTPPacket? {
        let b = Array(data)
        guard b.count >= 12, b[0] >> 6 == 2 else { return nil }
        func u16(_ i: Int) -> UInt16 { (UInt16(b[i]) << 8) | UInt16(b[i+1]) }
        func u32(_ i: Int) -> UInt32 { (UInt32(u16(i)) << 16) | UInt32(u16(i+2)) }
        var start = 12 + Int(b[0] & 15) * 4
        guard start <= b.count else { return nil }
        if b[0] & 16 != 0 {
            guard start + 4 <= b.count else { return nil }
            start += 4 + Int(u16(start + 2)) * 4
            guard start <= b.count else { return nil }
        }
        var end = b.count
        if b[0] & 32 != 0 {
            guard end > start, let last = b.last, last > 0, Int(last) <= end - start else { return nil }
            end -= Int(last)
        }
        return RTPPacket(marker: b[1] & 128 != 0, payloadType: b[1] & 127, sequence: u16(2), timestamp: u32(4), ssrc: u32(8), payload: Data(b[start..<end]))
    }
}
