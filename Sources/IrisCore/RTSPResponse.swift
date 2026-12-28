import Foundation

public struct RTSPResponse: Sendable {
    public let status: Int
    public let headers: [String: String]
    public let body: Data
    public var sequence: Int? { headers["cseq"].flatMap(Int.init) }
    public static func parse(_ data: Data) throws -> (response: RTSPResponse, consumed: Int)? {
        let delimiter = Data([13, 10, 13, 10])
        guard let boundary = data.range(of: delimiter) else {
            if data.count > 65536 { throw RTSPResponseError.invalidResponse }
            return nil
        }
        let headerSize = data.distance(from: data.startIndex, to: boundary.lowerBound)
        guard headerSize <= 65536,
              let header = String(data: data.prefix(headerSize), encoding: .utf8) else { throw RTSPResponseError.invalidResponse }
        let lines = header.components(separatedBy: "\r\n")
        let statusLine = lines.first?.split(separator: " ", maxSplits: 2) ?? []
        guard statusLine.count >= 2, statusLine[0] == "RTSP/1.0", let status = Int(statusLine[1]), (100...599).contains(status) else { throw RTSPResponseError.invalidResponse }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { throw RTSPResponseError.invalidResponse }
            let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { throw RTSPResponseError.invalidResponse }
            if let previous = headers[key] {
                guard key != "content-length", key != "cseq" else { throw RTSPResponseError.invalidResponse }
                headers[key] = previous + ", " + value
            } else { headers[key] = value }
        }
        let length: Int
        if let value = headers["content-length"] {
            guard let n = Int(value), (0...1_048_576).contains(n) else { throw RTSPResponseError.invalidResponse }
            length = n
        } else { length = 0 }
        let start = data.distance(from: data.startIndex, to: boundary.upperBound)
        guard data.count >= start + length else { return nil }
        return (RTSPResponse(status: status, headers: headers, body: Data(data.dropFirst(start).prefix(length))), start + length)
    }
}
public enum RTSPResponseError: Error {
    case invalidResponse
}
