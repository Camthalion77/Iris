import Foundation

public struct HAPDetectedVideo: Sendable {
    public let mode: HAPVideoMode
    public let profile: UInt8
    public let level: UInt8
}
public enum HAPCameraDetection {
    public static func detect(camera: CameraConfiguration, credentials: StoredCameraCredentials) async throws -> HAPDetectedVideo {
        guard let device = camera.deviceEndpoint else { throw HAPEndpointError.invalid }
        let info = try await CameraInspection.inspect(endpoint: device, credentials: ONVIFCredentials(username: credentials.username, password: credentials.password))
        let matches = zip(info.details, info.streams).filter { pair in
            var url = URLComponents(url: pair.1, resolvingAgainstBaseURL: false)
            url?.user = nil; url?.password = nil
            return url?.url == camera.streamEndpoint
        }
        guard matches.count == 1, let detail = matches.first?.0,
              detail.codec?.lowercased() == "h264",
              let w = detail.width, let h = detail.height, let f = detail.frameRate,
              let width = UInt16(exactly: w), let height = UInt16(exactly: h), let fps = UInt8(exactly: f),
              width > 0, height > 0, fps > 0 else { throw HAPEndpointError.invalid }
        let sdp = try RTSPClient(endpoint: camera.streamEndpoint, credentials: credentials).describe()
        guard let track = sdp.tracks.first(where: { $0.media == "video" && $0.codecs.values.contains(where: { $0.lowercased() == "h264" }) }),
              let pt = track.codecs.first(where: { $0.value.lowercased() == "h264" })?.key,
              let parameters = track.parameters[pt],
              let field = parameters.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }).first(where: { $0.lowercased().hasPrefix("profile-level-id=") }),
              let value = UInt32(field.dropFirst(17), radix: 16), field.dropFirst(17).count == 6 else { throw HAPEndpointError.invalid }
        let profile: UInt8
        switch value >> 16 { case 66: profile = 0; case 77: profile = 1; case 100: profile = 2; default: throw HAPEndpointError.invalid }
        let level: UInt8
        switch value & 255 { case 31: level = 0; case 32: level = 1; case 40: level = 2; default: throw HAPEndpointError.invalid }
        return HAPDetectedVideo(mode: .init(width: width, height: height, fps: fps), profile: profile, level: level)
    }
}
