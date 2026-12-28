import Foundation

public struct HAPVideoMode: Sendable {
    public let width: UInt16
    public let height: UInt16
    public let fps: UInt8
    public init(width: UInt16, height: UInt16, fps: UInt8) {
        self.width = width
        self.height = height
        self.fps = fps
    }
}
public enum HAPCameraCapabilities {
    private static func byte(_ type: UInt8, _ value: UInt8) -> TLV8Entry {
        .init(type: type, value: Data([value]))
    }
    private static func word(_ type: UInt8, _ value: UInt16) -> TLV8Entry {
        .init(type: type, value: Data([UInt8(truncatingIfNeeded: value), UInt8(value >> 8)]))
    }
    // H.264 profiles: baseline=0, main=1, high=2; levels: 3.1=0, 3.2=1, 4.0=2.
    public static func video(modes: [HAPVideoMode], profile: UInt8, level: UInt8) -> Data? {
        guard !modes.isEmpty, modes.count <= 16, profile <= 2, level <= 2,
              modes.allSatisfy({ $0.width > 0 && $0.height > 0 && $0.fps > 0 }) else { return nil }
        let parameters = TLV8.encode([byte(1, profile), byte(2, level), byte(3, 0)])
        var codec: [TLV8Entry] = [byte(1, 0), .init(type: 2, value: parameters)]
        for mode in modes {
            codec.append(.init(type: 3, value: TLV8.encode([word(1, mode.width), word(2, mode.height), byte(3, mode.fps)])))
        }
        return TLV8.encode([.init(type: 1, value: TLV8.encode(codec))])
    }
    // Only advertise audio after a compatible encoder or passthrough is verified.
    public static func audio(codec: UInt8, sampleRate: UInt8, channels: UInt8 = 1) -> Data? {
        guard codec <= 6, sampleRate <= 2, (1...2).contains(channels) else { return nil }
        let parameters = TLV8.encode([byte(1, channels), byte(2, 0), byte(3, sampleRate)])
        let configuration = TLV8.encode([byte(1, codec), .init(type: 2, value: parameters)])
        return TLV8.encode([.init(type: 1, value: configuration), byte(2, 0)])
    }
    public static var rtp: Data { TLV8.encode([byte(2, 0)]) }
    public static var available: Data { TLV8.encode([byte(1, 0)]) }
}
