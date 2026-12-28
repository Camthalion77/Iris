import Foundation

public struct SDPTrack: Sendable {
    public let media: String
    public let payloadTypes: [Int]
    public var control: String?
    public var codecs: [Int: String] = [:]
    public var parameters: [Int: String] = [:]
    public var clockRates: [Int: Int] = [:]
}
public struct SDPDescription: Sendable {
    public var control: String?
    public var tracks: [SDPTrack] = []
    public static func parse(_ data: Data) -> SDPDescription? {
        guard data.count <= 1_048_576, let source = String(data: data, encoding: .utf8) else { return nil }
        var result = SDPDescription()
        var current: Int?
        for raw in source.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("m=") {
                let parts = line.dropFirst(2).split(whereSeparator: { $0.isWhitespace })
                guard parts.count >= 4 else { current = nil; continue }
                let payloads = parts.dropFirst(3).compactMap { Int($0) }.filter { (0...127).contains($0) }
                result.tracks.append(SDPTrack(media: String(parts[0]), payloadTypes: payloads))
                current = result.tracks.count - 1
            } else if line.hasPrefix("a=control:") {
                let value = String(line.dropFirst(10))
                if let i = current { result.tracks[i].control = value }
                else { result.control = value }
            } else if let i = current, line.hasPrefix("a=rtpmap:") {
                let parts = line.dropFirst(9).split(separator: " ", maxSplits: 1)
                guard parts.count == 2, let pt = Int(parts[0]), result.tracks[i].payloadTypes.contains(pt) else { continue }
                let format = parts[1].split(separator: "/")
                guard format.count >= 2, let rate = Int(format[1]), rate > 0 else { continue }
                result.tracks[i].codecs[pt] = String(format[0])
                result.tracks[i].clockRates[pt] = rate
            } else if let i = current, line.hasPrefix("a=fmtp:") {
                let parts = line.dropFirst(7).split(separator: " ", maxSplits: 1)
                guard parts.count == 2, let pt = Int(parts[0]), result.tracks[i].payloadTypes.contains(pt) else { continue }
                result.tracks[i].parameters[pt] = String(parts[1])
            }
        }
        return result.tracks.isEmpty ? nil : result
    }
}
