import Foundation

public enum HAPCharacteristicWrite {
    public struct Request: Decodable, Sendable {
        public let aid: Int
        public let iid: Int
        public let value: Value?
        public let ev: Bool?
    }
    public enum Value: Decodable, Sendable {
        case bool(Bool), integer(Int), string(String)
        public init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .bool(b) }
            else if let i = try? c.decode(Int.self) { self = .integer(i) }
            else { self = .string(try c.decode(String.self)) }
        }
    }
    private struct Envelope: Decodable { let characteristics: [Request] }
    private struct Result: Encodable { let aid: Int; let iid: Int; let status: Int }
    public static func handle(_ body: Data, apply: (Request) async -> Int) async throws -> (status: String, body: Data) {
        let requests = try JSONDecoder().decode(Envelope.self, from: body).characteristics
        guard (1...64).contains(requests.count), requests.allSatisfy({ $0.aid > 0 && $0.iid > 0 }) else { throw HAPHTTPError.malformed }
        var results: [Result] = []
        for request in requests {
            let status: Int
            if request.ev != nil { status = -70406 }
            else if request.value == nil { status = -70410 }
            else { status = await apply(request) }
            results.append(.init(aid: request.aid, iid: request.iid, status: status))
        }
        if results.allSatisfy({ $0.status == 0 }) { return ("204 No Content", Data()) }
        struct Response: Encodable { let characteristics: [Result] }
        return ("207 Multi-Status", try JSONEncoder().encode(Response(characteristics: results)))
    }
}
