import Foundation

public struct RTSPSession: Sendable {
    public enum State: Sendable { case idle, configured, playing, closed }
    public private(set) var state: State = .idle
    public private(set) var identifier: String?
    public private(set) var timeout: Int = 60
    public private(set) var channels: [UInt8: String] = [:]
    public init() {}
    public mutating func acceptSetup(_ response: RTSPResponse, track: String, requested: ClosedRange<UInt8>) throws {
        guard state == .idle || state == .configured, response.status == 200,
              let session = response.headers["session"], let transport = response.headers["transport"] else { throw RTSPResponseError.invalidResponse }
        let parts = session.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let id = parts.first, !id.isEmpty, identifier == nil || identifier == id else { throw RTSPResponseError.invalidResponse }
        let parameters = transport.lowercased().split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parameters.first == "rtp/avp/tcp",
              parameters.contains("unicast"),
              parameters.contains("interleaved=\(requested.lowerBound)-\(requested.upperBound)"),
              channels[requested.lowerBound] == nil, channels[requested.upperBound] == nil else { throw RTSPResponseError.invalidResponse }
        identifier = id
        for part in parts.dropFirst() where part.lowercased().hasPrefix("timeout=") {
            if let value = Int(part.dropFirst(8)), value > 0 { timeout = value }
        }
        channels[requested.lowerBound] = track
        channels[requested.upperBound] = track
        state = .configured
    }
    public mutating func acceptPlay(_ response: RTSPResponse) throws {
        guard state == .configured, response.status == 200 else { throw RTSPResponseError.invalidResponse }
        state = .playing
    }
    public mutating func close() { state = .closed; identifier = nil; channels.removeAll() }
    public static func controlURL(_ control: String, base: URL) -> URL? {
        guard !control.isEmpty else { return nil }
        if control == "*" { return base }
        guard let url = URL(string: control, relativeTo: base)?.absoluteURL,
              url.scheme?.lowercased() == "rtsp", url.host?.lowercased() == base.host?.lowercased(),
              (url.port ?? 554) == (base.port ?? 554), url.user == nil, url.password == nil else { return nil }
        return url
    }
}
