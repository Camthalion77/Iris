import Foundation

public struct HAPPreparedTransport {
    public let sessionID: Data
    public let response: Data
    public let video: SRTPUDPSender
    public let audio: SRTPUDPSender
    public let videoSSRC: UInt32
    public let audioSSRC: UInt32
}

public enum HAPCameraController {
    public static func prepare(_ endpoints: HAPStreamEndpoints, authenticatedPeer: String, localAddress: String) throws -> HAPPreparedTransport {
        let parts = authenticatedPeer.split(separator: ".").compactMap { UInt8($0) }
        guard endpoints.address == authenticatedPeer, parts.count == 4,
              parts[0] > 0, parts[0] < 224, parts[0] != 127,
              parts[3] != 255 else { throw HAPEndpointError.invalid }
        let videoSSRC = UInt32.random(in: 1...UInt32.max)
        var audioSSRC = UInt32.random(in: 1...UInt32.max)
        while audioSSRC == videoSSRC { audioSSRC = UInt32.random(in: 1...UInt32.max) }
        func random(_ count: Int) -> Data { Data((0..<count).map { _ in UInt8.random(in: 0...255) }) }
        func configuration() throws -> SRTPConfiguration {
            try SRTPConfiguration(suite: .aes128CMHMACSHA1_80, masterKey: random(16), masterSalt: random(14))
        }
        let videoKey = try configuration()
        let audioKey = try configuration()
        let video = try SRTPUDPSender(localAddress: localAddress, peerAddress: authenticatedPeer, peerPort: endpoints.videoPort, crypto: LibSRTPContext(configuration: endpoints.videoCrypto, ssrc: videoSSRC))
        let audio = try SRTPUDPSender(localAddress: localAddress, peerAddress: authenticatedPeer, peerPort: endpoints.audioPort, crypto: LibSRTPContext(configuration: endpoints.audioCrypto, ssrc: audioSSRC))
        let response = try endpoints.response(localAddress: localAddress, videoPort: video.localPort, audioPort: audio.localPort, videoSSRC: videoSSRC, audioSSRC: audioSSRC, videoCrypto: videoKey, audioCrypto: audioKey)
        return HAPPreparedTransport(sessionID: endpoints.sessionID, response: response, video: video, audio: audio, videoSSRC: videoSSRC, audioSSRC: audioSSRC)
    }
}
