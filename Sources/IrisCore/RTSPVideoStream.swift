import Foundation

// Single-threaded stream. The caller owns its lifetime.
public final class RTSPVideoStream {
    private let connection: RTSPConnection
    private let endpoint: URL
    private let credentials: StoredCameraCredentials?
    private var sequence = 0
    private var challenge: String?
    private var session = RTSPSession()
    private var assembler = H264AccessUnitAssembler()
    private var payloadType: Int = -1
    private var playURL: URL
    public init(endpoint: URL, credentials: StoredCameraCredentials? = nil) throws {
        self.endpoint = endpoint
        self.playURL = endpoint
        self.credentials = credentials
        self.connection = try RTSPConnection(endpoint: endpoint)
    }
    private func send(_ method: RTSPRequest.Method, url: URL, channels: ClosedRange<UInt8>? = nil) throws -> RTSPResponse {
        for attempt in 0...1 {
            sequence += 1
            let request = try RTSPRequest(method: method, endpoint: url, sequence: sequence, session: session.identifier, channels: channels)
            var authorization: String?
            if let challenge, let credentials {
                if challenge.lowercased().hasPrefix("digest ") {
                    authorization = RTSPDigest.authorization(challenge: challenge, request: request, username: credentials.username, password: credentials.password, nonceCount: UInt32(truncatingIfNeeded: sequence))
                } else if challenge.lowercased().hasPrefix("basic ") {
                    authorization = RTSPAuthentication.basic(username: credentials.username, password: credentials.password)
                }
                guard authorization != nil else { throw RTSPClientError.unsupportedAuthentication }
            }
            let response = try connection.exchange(request, authorization: authorization)
            if response.status == 401, attempt == 0, credentials != nil, let value = response.headers["www-authenticate"] {
                challenge = value
                continue
            }
            guard response.status == 200 else { throw RTSPClientError.status(response.status) }
            return response
        }
        throw RTSPClientError.unsupportedAuthentication
    }
    public func start() throws {
        guard session.state == .idle else { throw RTSPResponseError.invalidResponse }
        let response = try send(.describe, url: endpoint)
        guard let sdp = SDPDescription.parse(response.body),
              let track = sdp.tracks.first(where: { $0.media == "video" && $0.codecs.values.contains(where: { $0.lowercased() == "h264" }) }),
              let pt = track.codecs.first(where: { $0.value.lowercased() == "h264" })?.key,
              let control = track.control else { throw RTSPClientError.invalidSDP }
        let base = response.headers["content-base"].flatMap { RTSPSession.controlURL($0, base: endpoint) } ?? endpoint
        guard let trackURL = RTSPSession.controlURL(control, base: base) else { throw RTSPClientError.invalidSDP }
        playURL = RTSPSession.controlURL(sdp.control ?? "*", base: base) ?? endpoint
        payloadType = pt
        if let fmtp = track.parameters[pt] {
            for part in fmtp.split(separator: ";") {
                let value = part.trimmingCharacters(in: .whitespaces)
                if value.hasPrefix("sprop-parameter-sets=") { assembler.seed(spropParameterSets: String(value.dropFirst(21))) }
            }
        }
        let setup = try send(.setup, url: trackURL, channels: 0...1)
        try session.acceptSetup(setup, track: "video", requested: 0...1)
        try session.acceptPlay(send(.play, url: playURL))
    }
    public func nextAccessUnit() throws -> H264AccessUnit? {
        guard session.state == .playing else { throw RTSPResponseError.invalidResponse }
        let frame = try connection.nextFrame()
        guard frame.channel == 0, let packet = RTPPacket.parse(frame.payload), Int(packet.payloadType) == payloadType else { return nil }
        return assembler.consume(packet)
    }
    public func stop() throws {
        defer { session.close() }
        if session.identifier != nil { _ = try send(.teardown, url: playURL) }
    }
}
