import Foundation
public enum CameraFeature: String, Codable, Hashable, Sendable {
    case video, microphone, talkback, motion, ptz
}
public struct Camera: Codable, Sendable {
    public let id: UUID
    public let name: String
    public let endpoint: URL
    public let features: Set<CameraFeature>
    public init(id: UUID = UUID(), name: String, endpoint: URL, features: Set<CameraFeature> = []) {
        self.id = id
        self.name = name
        self.endpoint = endpoint
        self.features = features
    }
}
public protocol CameraDriver: Sendable {
    func discover() async throws -> [Camera]
    func probe(_ camera: Camera) async throws -> Set<CameraFeature>
}
public protocol TalkbackDriver: CameraDriver {
    func sendAudio(_ data: Data, to camera: Camera) async throws
}
