import Foundation

public enum HAPVideoPipeline {
    public static func annexBUnits(_ data: Data) -> [Data] {
        let bytes = Array(data)
        var starts: [(Int, Int)] = []
        var i = 0
        while i + 2 < bytes.count {
            if bytes[i] == 0 && bytes[i+1] == 0 {
                if bytes[i+2] == 1 { starts.append((i, i+3)); i += 3; continue }
                if i+3 < bytes.count && bytes[i+2] == 0 && bytes[i+3] == 1 {
                    starts.append((i, i+4)); i += 4; continue
                }
            }
            i += 1
        }
        return starts.enumerated().compactMap { index, start in
            var end = index+1 < starts.count ? starts[index+1].0 : bytes.count
            while end > start.1 && bytes[end-1] == 0 { end -= 1 }
            guard end > start.1 else { return nil }
            return Data(bytes[start.1..<end])
        }
    }
    // Run on a dedicated worker; the caller owns the sender and session lifecycle.
    public static func run(stream: RTSPVideoStream, sender: SRTPUDPSender, sequence: UInt16, ssrc: UInt32, payloadType: UInt8, maxPayload: Int = 1200, shouldStop: () -> Bool) throws {
        var packetizer = H264RTPPacketizer(sequence: sequence, ssrc: ssrc, payloadType: payloadType, maxPayload: max(256, min(1200, maxPayload)))
        let timestampBase = UInt32.random(in: UInt32.min...UInt32.max)
        var firstTimestamp: UInt32?
        var started = false
        var report = RTCPSenderReport(ssrc: ssrc)
        var lastReport = ProcessInfo.processInfo.systemUptime
        try stream.start()
        defer { try? stream.stop() }
        while !shouldStop() {
            guard let unit = try stream.nextAccessUnit() else { continue }
            guard started || unit.isKeyframe else { continue }
            let nals = annexBUnits(unit.annexB)
            guard !nals.isEmpty else { continue }
            started = true
            if firstTimestamp == nil { firstTimestamp = unit.timestamp }
            let timestamp = timestampBase &+ (unit.timestamp &- (firstTimestamp ?? unit.timestamp))
            for packet in packetizer.packetize(units: nals, timestamp: timestamp) {
                if shouldStop() { return }
                try sender.sendRTP(packet)
                report.record(payloadBytes: max(0, packet.count - 12), timestamp: timestamp)
            }
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastReport >= 5 {
                try sender.sendRTCP(report.compound(cname: "iris-\(ssrc)"))
                lastReport = now
            }
        }
    }
}
