import Foundation

public struct RTCPSenderReport {
    public let ssrc: UInt32
    private var packetCount: UInt32 = 0
    private var octetCount: UInt32 = 0
    private var lastTimestamp: UInt32 = 0
    public init(ssrc: UInt32) { self.ssrc = ssrc }
    public mutating func record(payloadBytes: Int, timestamp: UInt32) {
        guard payloadBytes >= 0 else { return }
        packetCount &+= 1
        octetCount &+= UInt32(truncatingIfNeeded: payloadBytes)
        lastTimestamp = timestamp
    }
    private func word(_ value: UInt32) -> Data {
        Data([UInt8(value >> 24), UInt8(truncatingIfNeeded: value >> 16), UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)])
    }
    public func compound(at date: Date = Date(), cname: String) -> Data {
        let unix = date.timeIntervalSince1970
        let ntp = unix + 2_208_988_800
        let whole = floor(ntp)
        let seconds = UInt32(truncatingIfNeeded: Int64(whole))
        let fraction = UInt32((ntp - whole) * 4_294_967_296)
        var report = Data([0x80, 200, 0, 6])
        for value in [ssrc, seconds, fraction, lastTimestamp, packetCount, octetCount] { report += word(value) }
        let name = Data(cname.utf8.prefix(255))
        var chunk = word(ssrc) + Data([1, UInt8(name.count)]) + name + Data([0])
        while chunk.count % 4 != 0 { chunk.append(0) }
        let length = UInt16(chunk.count / 4)
        report += Data([0x81, 202, UInt8(length >> 8), UInt8(truncatingIfNeeded: length)]) + chunk
        return report
    }
}
