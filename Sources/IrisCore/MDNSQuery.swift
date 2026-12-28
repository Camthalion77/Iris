import Foundation

public enum MDNSQuery {
    public struct Question {
        public let labels: [String]
        public let type: UInt16
        public let unicastRequested: Bool
    }
    public static func parse(_ packet: Data) -> [Question]? {
        let bytes = Array(packet)
        guard bytes.count >= 12, bytes.count <= 9000, bytes[2] & 0x80 == 0, bytes[2] & 0x78 == 0 else { return nil }
        func word(_ i: Int) -> UInt16 { UInt16(bytes[i]) << 8 | UInt16(bytes[i+1]) }
        let count = Int(word(4))
        guard count <= 64 else { return nil }
        var cursor = 12
        var questions: [Question] = []
        for _ in 0..<count {
            var labels: [String] = []
            var position = cursor
            var jumped = false
            var visited = Set<Int>()
            var expanded = 1
            while true {
                guard position < bytes.count, visited.insert(position).inserted, visited.count <= 128 else { return nil }
                let length = Int(bytes[position])
                if length == 0 {
                    if !jumped { cursor = position + 1 }
                    break
                }
                if length & 0xc0 == 0xc0 {
                    guard position + 1 < bytes.count else { return nil }
                    let target = ((length & 0x3f) << 8) | Int(bytes[position+1])
                    guard target < position else { return nil }
                    if !jumped { cursor = position + 2 }
                    jumped = true
                    position = target
                    continue
                }
                guard length <= 63, position + 1 + length <= bytes.count else { return nil }
                expanded += length + 1
                guard expanded <= 255, let label = String(bytes: bytes[(position+1)..<(position+1+length)], encoding: .utf8) else { return nil }
                labels.append(label.lowercased())
                position += length + 1
            }
            guard cursor + 4 <= bytes.count else { return nil }
            let type = word(cursor), cls = word(cursor+2)
            cursor += 4
            if cls & 0x7fff == 1 || cls & 0x7fff == 255 {
                questions.append(.init(labels: labels, type: type, unicastRequested: cls & 0x8000 != 0))
            }
        }
        return questions
    }
    public static func matches(_ question: Question, service: HAPAdvertisement, hostname: String) -> Bool {
        let kind = ["_hap", "_tcp", "local"]
        if question.labels == kind { return question.type == 12 || question.type == 255 }
        if question.labels == [service.name.lowercased()] + kind { return [16, 33, 255].contains(question.type) }
        if question.labels == [hostname.lowercased(), "local"] { return question.type == 1 || question.type == 255 }
        return false
    }
}
