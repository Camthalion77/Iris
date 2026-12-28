import Foundation

public struct TLV8Entry: Equatable, Sendable {
    public let type: UInt8
    public let value: Data
    public init(type: UInt8, value: Data) {
        self.type = type
        self.value = value
    }
}

public enum TLV8Error: Error {
    case truncated, tooLarge
}

public enum TLV8 {
    public static func encode(_ entries: [TLV8Entry]) -> Data {
        var result = Data()
        var previous: UInt8?
        for entry in entries {
            if previous == entry.type { result.append(contentsOf: [255, 0]) }
            previous = entry.type
            if entry.value.isEmpty {
                result.append(contentsOf: [entry.type, 0])
                continue
            }
            var offset = 0
            while offset < entry.value.count {
                let length = min(255, entry.value.count - offset)
                result.append(contentsOf: [entry.type, UInt8(length)])
                result.append(entry.value.dropFirst(offset).prefix(length))
                offset += length
            }
        }
        return result
    }
    public static func decode(_ data: Data) throws -> [TLV8Entry] {
        guard data.count <= 1_048_576 else { throw TLV8Error.tooLarge }
        let bytes = Array(data)
        var entries: [TLV8Entry] = []
        var offset = 0
        var previousLength = 0
        while offset < bytes.count {
            guard bytes.count - offset >= 2 else { throw TLV8Error.truncated }
            let type = bytes[offset]
            let length = Int(bytes[offset + 1])
            offset += 2
            guard bytes.count - offset >= length else { throw TLV8Error.truncated }
            let value = Data(bytes[offset..<offset + length])
            if previousLength == 255, let last = entries.last, last.type == type {
                entries[entries.count - 1] = TLV8Entry(type: type, value: last.value + value)
            } else {
                entries.append(TLV8Entry(type: type, value: value))
            }
            previousLength = length
            offset += length
        }
        return entries
    }
}
