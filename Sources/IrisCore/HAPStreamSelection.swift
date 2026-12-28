import Foundation

public enum HAPStreamCommand: UInt8, Sendable {
    case end = 0, start = 1, suspend = 2, resume = 3, reconfigure = 4
}
public struct HAPStreamSelection: Sendable {
    public struct Video: Sendable {
        public let width: UInt16
        public let height: UInt16
        public let fps: UInt8
        public let payloadType: UInt8
        public let ssrc: UInt32
        public let maxBitrate: UInt16
        public let maxMTU: UInt16?
    }
    public let sessionID: Data
    public let command: HAPStreamCommand
    public let video: Video?
    private static func field(_ entries: [TLV8Entry], _ type: UInt8, optional: Bool = false) throws -> Data? {
        let matches = entries.filter { $0.type == type }
        if matches.isEmpty && optional { return nil }
        guard matches.count == 1 else { throw HAPEndpointError.invalid }
        return matches[0].value
    }
    private static func number(_ entries: [TLV8Entry], _ type: UInt8, _ size: Int) throws -> UInt32 {
        guard let data = try field(entries, type), data.count == size else { throw HAPEndpointError.invalid }
        return data.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << ($1.offset * 8) }
    }
    public static func parse(_ data: Data) throws -> HAPStreamSelection {
        let root = try TLV8.decode(data)
        guard let control = try field(root, 1) else { throw HAPEndpointError.invalid }
        let session = try TLV8.decode(control)
        guard let id = try field(session, 1), id.count == 16,
              let command = HAPStreamCommand(rawValue: UInt8(try number(session, 2, 1))) else { throw HAPEndpointError.invalid }
        guard command == .start || command == .reconfigure else {
            return .init(sessionID: id, command: command, video: nil)
        }
        guard let videoData = try field(root, 2) else { throw HAPEndpointError.invalid }
        let video = try TLV8.decode(videoData)
        guard try number(video, 1, 1) == 0,
              let attributes = try field(video, 3), let rtp = try field(video, 4) else { throw HAPEndpointError.invalid }
        let a = try TLV8.decode(attributes), r = try TLV8.decode(rtp)
        let width = UInt16(try number(a, 1, 2)), height = UInt16(try number(a, 2, 2))
        let fps = UInt8(try number(a, 3, 1)), payload = UInt8(try number(r, 1, 1))
        let ssrc = try number(r, 2, 4), bitrate = UInt16(try number(r, 3, 2))
        let mtu = try field(r, 5, optional: true).map { value -> UInt16 in
            let bytes = Array(value)
            guard bytes.count == 2 else { throw HAPEndpointError.invalid }
            return UInt16(bytes[0]) | UInt16(bytes[1]) << 8
        }
        guard width > 0, height > 0, fps > 0, payload >= 96, payload <= 127, bitrate > 0 else { throw HAPEndpointError.invalid }
        return .init(sessionID: id, command: command, video: .init(width: width, height: height, fps: fps, payloadType: payload, ssrc: ssrc, maxBitrate: bitrate, maxMTU: mtu))
    }
}
