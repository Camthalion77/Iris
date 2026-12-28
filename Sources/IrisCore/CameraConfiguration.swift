import Foundation

public struct CameraConfiguration: Codable, Sendable {
    public let id: UUID
    public var name: String
    public var deviceEndpoint: URL?
    public var streamEndpoint: URL
    public init(name: String, deviceEndpoint: URL? = nil, streamEndpoint: URL) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              streamEndpoint.scheme?.lowercased() == "rtsp",
              streamEndpoint.host != nil,
              streamEndpoint.user == nil, streamEndpoint.password == nil,
              deviceEndpoint?.user == nil, deviceEndpoint?.password == nil else {
            throw ONVIFClientError.invalidEndpoint
        }
        if let deviceEndpoint {
            guard ["http", "https"].contains(deviceEndpoint.scheme?.lowercased() ?? ""), deviceEndpoint.host != nil else {
                throw ONVIFClientError.invalidEndpoint
            }
        }
        self.id = UUID()
        self.name = name
        self.deviceEndpoint = deviceEndpoint
        self.streamEndpoint = streamEndpoint
    }
}
