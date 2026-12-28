import Foundation

public enum RTSPClientError: Error {
    case status(Int), unsupportedAuthentication, invalidSDP
}
public struct RTSPClient: Sendable {
    public let endpoint: URL
    private let credentials: StoredCameraCredentials?
    public init(endpoint: URL, credentials: StoredCameraCredentials? = nil) {
        self.endpoint = endpoint
        self.credentials = credentials
    }
    public func describe() throws -> SDPDescription {
        let first = try RTSPRequest(method: .describe, endpoint: endpoint, sequence: 1)
        let connection = try RTSPConnection(endpoint: endpoint)
        var response = try connection.exchange(first)
        if response.status == 401 {
            guard let credentials, let challenge = response.headers["www-authenticate"] else { throw RTSPClientError.unsupportedAuthentication }
            let retry = try RTSPRequest(method: .describe, endpoint: endpoint, sequence: 2)
            let authorization: String?
            if challenge.lowercased().hasPrefix("digest ") {
                authorization = RTSPDigest.authorization(challenge: challenge, request: retry, username: credentials.username, password: credentials.password)
            } else if challenge.lowercased().hasPrefix("basic ") {
                authorization = RTSPAuthentication.basic(username: credentials.username, password: credentials.password)
            } else { authorization = nil }
            guard let authorization else { throw RTSPClientError.unsupportedAuthentication }
            response = try connection.exchange(retry, authorization: authorization)
        }
        guard response.status == 200 else { throw RTSPClientError.status(response.status) }
        guard let description = SDPDescription.parse(response.body) else { throw RTSPClientError.invalidSDP }
        return description
    }
}
