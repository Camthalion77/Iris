import Foundation

public enum RTSPError: Error {
    case invalidEndpoint
    case invalidSequence
}
public struct RTSPRequest: Sendable {
    public enum Method: String, Sendable {
        case options = "OPTIONS"
        case describe = "DESCRIBE"
    }
    public let method: Method
    public let endpoint: URL
    public let sequence: Int
    public init(method: Method, endpoint: URL, sequence: Int) throws {
        guard endpoint.scheme?.lowercased() == "rtsp", endpoint.host != nil,
              endpoint.user == nil, endpoint.password == nil,
              !endpoint.absoluteString.contains("\r"), !endpoint.absoluteString.contains("\n") else {
            throw RTSPError.invalidEndpoint
        }
        guard sequence > 0 else { throw RTSPError.invalidSequence }
        self.method = method
        self.endpoint = endpoint
        self.sequence = sequence
    }
    public func encoded(authorization: String? = nil) -> Data {
        var request = "\(method.rawValue) \(endpoint.absoluteString) RTSP/1.0\r\nCSeq: \(sequence)\r\nUser-Agent: Iris\r\n"
        if method == .describe { request += "Accept: application/sdp\r\n" }
        if let authorization, !authorization.contains("\r"), !authorization.contains("\n") {
            request += "Authorization: \(authorization)\r\n"
        }
        return Data((request + "\r\n").utf8)
    }
}
