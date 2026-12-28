import Foundation

public struct H264AccessUnit: Sendable {
    public let timestamp: UInt32
    public let isKeyframe: Bool
    public let annexB: Data
}
public struct H264AccessUnitAssembler: Sendable {
    private var decoder = H264Depacketizer()
    private var parameters = H264ParameterSets()
    private var units: [Data] = []
    private var size = 0
    private var timestamp: UInt32?
    private var source: UInt32?
    private var expected: UInt16?
    private var damaged = false
    public init() {}
    public mutating func seed(spropParameterSets: String) {
        parameters.seed(spropParameterSets: spropParameterSets)
    }
    public mutating func consume(_ packet: RTPPacket) -> H264AccessUnit? {
        if source != packet.ssrc {
            decoder = H264Depacketizer()
            if source != nil { parameters = H264ParameterSets() }
            expected = nil
            timestamp = nil
            source = packet.ssrc
        }
        let gap = expected.map { $0 != packet.sequence } ?? false
        expected = packet.sequence &+ 1
        if timestamp != packet.timestamp {
            units.removeAll(keepingCapacity: true)
            size = 0
            damaged = false
            timestamp = packet.timestamp
            decoder = H264Depacketizer()
        }
        if gap { damaged = true; decoder = H264Depacketizer() }
        for nal in decoder.consume(packet) {
            guard nal.count <= 16_777_216 - size, units.count < 4096 else {
                damaged = true; break
            }
            units.append(nal)
            size += nal.count
        }
        guard packet.marker else { return nil }
        defer { units.removeAll(keepingCapacity: true); size = 0; timestamp = nil }
        guard !damaged, !units.isEmpty else { return nil }
        let keyframe = units.contains { ($0.first ?? 0) & 31 == 5 }
        return H264AccessUnit(timestamp: packet.timestamp, isKeyframe: keyframe, annexB: parameters.annexB(units))
    }
}
