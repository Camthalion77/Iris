import Foundation

public struct RTSPInterleavedFrame: Sendable {
    public let channel: UInt8
    public let payload: Data
    public static func parse(_ data: Data) -> (frame: RTSPInterleavedFrame, consumed: Int)? {
        guard data.count >= 4 else { return nil }
        let header = Array(data.prefix(4))
        guard header[0] == 0x24 else { return nil }
        let length = Int(header[2]) * 256 + Int(header[3])
        guard data.count >= length + 4 else { return nil }
        return (RTSPInterleavedFrame(channel: header[1], payload: Data(data.dropFirst(4).prefix(length))), length + 4)
    }
}
public enum RTSPWireMessage: Sendable {
    case response(RTSPResponse)
    case interleaved(RTSPInterleavedFrame)
}
public struct RTSPWireDecoder: Sendable {
    private var buffer = Data()
    public init() {}
    public mutating func append(_ data: Data) throws {
        guard data.count <= 2_097_152 - buffer.count else { throw RTSPResponseError.invalidResponse }
        buffer.append(data)
    }
    public mutating func next() throws -> RTSPWireMessage? {
        guard let first = buffer.first else { return nil }
        if first == 0x24 {
            guard let parsed = RTSPInterleavedFrame.parse(buffer) else { return nil }
            buffer.removeFirst(parsed.consumed)
            return .interleaved(parsed.frame)
        }
        guard let parsed = try RTSPResponse.parse(buffer) else { return nil }
        buffer.removeFirst(parsed.consumed)
        return .response(parsed.response)
    }
}
