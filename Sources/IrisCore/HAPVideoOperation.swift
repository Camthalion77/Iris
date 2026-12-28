import Foundation

// Ownership of the sender is transferred to a single video worker.
private final class VideoSenderTransfer: @unchecked Sendable {
    let sender: SRTPUDPSender
    init(_ sender: SRTPUDPSender) { self.sender = sender }
}
public enum HAPVideoOperation {
    public static func make(transport: HAPPreparedTransport, selection: HAPStreamSelection, endpoint: URL, credentials: StoredCameraCredentials?) throws -> HAPVideoSession.Operation {
        guard selection.command == .start, selection.sessionID == transport.sessionID,
              let video = selection.video, video.ssrc == transport.videoSSRC else { throw HAPEndpointError.invalid }
        let mtu = Int(video.maxMTU ?? 1378)
        guard mtu >= 320 else { throw HAPEndpointError.invalid }
        let payload = min(1200, mtu - 50)
        let sender = VideoSenderTransfer(transport.video)
        let ssrc = transport.videoSSRC
        return { shouldStop in
            guard !shouldStop() else { return }
            let stream = try RTSPVideoStream(endpoint: endpoint, credentials: credentials)
            try HAPVideoPipeline.run(stream: stream, sender: sender.sender, sequence: UInt16.random(in: 0...UInt16.max), ssrc: ssrc, payloadType: video.payloadType, maxPayload: payload, shouldStop: shouldStop)
        }
    }
}
