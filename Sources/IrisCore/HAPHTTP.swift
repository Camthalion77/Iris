import Foundation

public struct HAPHTTPRequest {
    public let method: String
    public let path: String
    public let body: Data
}
public enum HAPHTTPError: Error { case malformed, tooLarge }
public struct HAPHTTPDecoder {
    private var buffer = Data()
    public init() {}
    public mutating func append(_ data: Data) throws {
        guard data.count <= 1_114_112 - buffer.count else { throw HAPHTTPError.tooLarge }
        buffer.append(data)
    }
    public mutating func next() throws -> HAPHTTPRequest? {
        guard let boundary = buffer.range(of: Data([13,10,13,10])) else {
            guard buffer.count <= 16384 else { throw HAPHTTPError.tooLarge }
            return nil
        }
        guard boundary.lowerBound <= 16384,
              let header = String(data: buffer.prefix(boundary.lowerBound), encoding: .utf8) else { throw HAPHTTPError.malformed }
        let lines = header.components(separatedBy: "\r\n")
        let parts = lines[0].split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[2] == "HTTP/1.1", parts[1].hasPrefix("/") else { throw HAPHTTPError.malformed }
        var length: Int?
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { throw HAPHTTPError.malformed }
            let name = line[..<colon].lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if name == "transfer-encoding" { throw HAPHTTPError.malformed }
            if name == "content-length" {
                guard length == nil, !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }), let n = Int(value), n <= 1_048_576 else { throw HAPHTTPError.malformed }
                length = n
            }
        }
        let end = boundary.upperBound + (length ?? 0)
        guard buffer.count >= end else { return nil }
        let request = HAPHTTPRequest(method: String(parts[0]), path: String(parts[1]), body: Data(buffer[boundary.upperBound..<end]))
        buffer = Data(buffer.dropFirst(end))
        return request
    }
}
public enum HAPHTTPResponse {
    public static func pairing(_ body: Data) -> Data {
        Data("HTTP/1.1 200 OK\r\nContent-Type: application/pairing+tlv8\r\nContent-Length: \(body.count)\r\n\r\n".utf8) + body
    }
}
