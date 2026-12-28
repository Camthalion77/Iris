import Foundation

// MD5 is used only for legacy RTSP Digest interoperability.
public enum LegacyMD5 {
    public static func hex(_ string: String) -> String {
        var bytes = Array(string.utf8)
        let bits = UInt64(bytes.count) &* 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 { bytes.append(0) }
        for i in 0..<8 { bytes.append(UInt8(truncatingIfNeeded: bits >> (8 * i))) }
        let shifts = [7,12,17,22,5,9,14,20,4,11,16,23,6,10,15,21]
        let constants = (1...64).map { UInt32(abs(sin(Double($0))) * 4294967296.0) }
        var state: [UInt32] = [0x67452301,0xefcdab89,0x98badcfe,0x10325476]
        for offset in stride(from: 0, to: bytes.count, by: 64) {
            var words = [UInt32](repeating: 0, count: 16)
            for i in 0..<16 {
                for j in 0..<4 { words[i] |= UInt32(bytes[offset + i * 4 + j]) << (j * 8) }
            }
            var a = state[0], b = state[1], c = state[2], d = state[3]
            for i in 0..<64 {
                let f: UInt32
                let g: Int
                switch i {
                case 0..<16: f = (b & c) | (~b & d); g = i
                case 16..<32: f = (d & b) | (~d & c); g = (5 * i + 1) % 16
                case 32..<48: f = b ^ c ^ d; g = (3 * i + 5) % 16
                default: f = c ^ (b | ~d); g = (7 * i) % 16
                }
                let x = a &+ f &+ constants[i] &+ words[g]
                let s = shifts[(i / 16) * 4 + i % 4]
                let rotated = (x << s) | (x >> (32 - s))
                a = d; d = c; c = b; b = b &+ rotated
            }
            state[0] = state[0] &+ a; state[1] = state[1] &+ b
            state[2] = state[2] &+ c; state[3] = state[3] &+ d
        }
        return state.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }.map { String(format: "%02x", Int($0)) }.joined()
    }
}
