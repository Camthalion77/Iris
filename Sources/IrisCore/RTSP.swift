import Foundation

public enum RTSPError: Error {
    case invalidEndpoint
    case invalidSequence
}
public struct RTSPRequest: Sendable {
    public enum Method: String, Sendable {
        case options = "OPTIONS"
        case describe = "DESCRIBE"
        case setup = "SETUP"
        case play = "PLAY"
        case teardown = "TEARDOWN"
        case getParameter = "GET_PARAMETER"
    }
    public let method: Method
    public let endpoint: URL
    public let sequence: Int
    public let session: String?
    public let channels: ClosedRange<UInt8>?
    public init(method: Method, endpoint: URL, sequence: Int, session: String? = nil, channels: ClosedRange<UInt8>? = nil) throws {
        guard endpoint.scheme?.lowercased() == "rtsp", endpoint.host != nil,
              endpoint.user == nil, endpoint.password == nil,
              !endpoint.absoluteString.contains("\r"), !endpoint.absoluteString.contains("\n") else {
            throw RTSPError.invalidEndpoint
        }
        guard sequence > 0 else { throw RTSPError.invalidSequence }
        self.method = method
        self.endpoint = endpoint
        guard session.map({ !$0.isEmpty && !$0.contains(where: { $0.isNewline }) }) ?? true else { throw RTSPError.invalidEndpoint }
        if method == .setup {
            guard let channels, Int(channels.upperBound) == Int(channels.lowerBound) + 1 else { throw RTSPError.invalidEndpoint }
        }
        if method == .play || method == .teardown || method == .getParameter {
            guard session != nil else { throw RTSPError.invalidEndpoint }
        }
        self.sequence = sequence
        self.session = session
        self.channels = channels
    }
    public func encoded(authorization: String? = nil) -> Data {
        var request = "\(method.rawValue) \(endpoint.absoluteString) RTSP/1.0\r\nCSeq: \(sequence)\r\nUser-Agent: Iris\r\n"
        if method == .describe { request += "Accept: application/sdp\r\n" }
        if let session { request += "Session: \(session)\r\n" }
        if method == .setup, let channels {
            request += "Transport: RTP/AVP/TCP;unicast;interleaved=\(channels.lowerBound)-\(channels.upperBound)\r\n"
        }
        if let authorization, !authorization.contains("\r"), !authorization.contains("\n") {
            request += "Authorization: \(authorization)\r\n"
        }
        return Data((request + "\r\n").utf8)
    }
}
