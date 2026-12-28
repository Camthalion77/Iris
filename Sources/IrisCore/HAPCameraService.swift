import Foundation

public struct HAPCameraService: Sendable {
    public static let serviceIID = 10
    public static let statusIID = 11
    public static let videoIID = 12
    public static let audioIID = 13
    public static let rtpIID = 14
    public static let endpointsIID = 15
    public static let selectionIID = 16
    public static let activeIID = 17
    public let video: Data
    public let audio: Data
    public init(video: Data, audio: Data) {
        self.video = video
        self.audio = audio
    }
    public func json() -> [String: Any] {
        func tlv(_ iid: Int, _ type: String, _ perms: [String], _ value: Data) -> [String: Any] {
            ["iid": iid, "type": type, "format": "tlv8", "perms": perms, "value": value.base64EncodedString()]
        }
        return ["iid": Self.serviceIID, "type": "110", "primary": true, "characteristics": [
            tlv(Self.statusIID, "120", ["pr", "ev"], HAPCameraCapabilities.available),
            tlv(Self.videoIID, "114", ["pr"], video),
            tlv(Self.audioIID, "115", ["pr"], audio),
            tlv(Self.rtpIID, "116", ["pr"], HAPCameraCapabilities.rtp),
            tlv(Self.endpointsIID, "118", ["pr", "pw"], Data()),
            tlv(Self.selectionIID, "117", ["pr", "pw"], Data()),
            ["iid": Self.activeIID, "type": "B0", "format": "uint8", "perms": ["pr", "pw", "ev"], "value": 1, "minValue": 0, "maxValue": 1, "minStep": 1]
        ]]
    }
}
