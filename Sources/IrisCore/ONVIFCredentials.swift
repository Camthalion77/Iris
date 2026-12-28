import Foundation

public struct ONVIFCredentials: Sendable {
    public let username: String
    private let password: String
    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }
    private func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&apos;")
    }
    public func authenticate(_ envelope: Data) -> Data {
        var generator = SystemRandomNumberGenerator()
        let nonce = Data((0..<20).map { _ in UInt8.random(in: 0...255, using: &generator) })
        let formatter = ISO8601DateFormatter()
        let created = formatter.string(from: Date())
        let digest = SHA1.hash(nonce + Data(created.utf8) + Data(password.utf8)).base64EncodedString()
        let header = """
        <s:Header><wsse:Security s:mustUnderstand="1" xmlns:wsse="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd" xmlns:wsu="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd"><wsse:UsernameToken><wsse:Username>\(escape(username))</wsse:Username><wsse:Password Type="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0#PasswordDigest">\(digest)</wsse:Password><wsse:Nonce EncodingType="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-soap-message-security-1.0#Base64Binary">\(nonce.base64EncodedString())</wsse:Nonce><wsu:Created>\(created)</wsu:Created></wsse:UsernameToken></wsse:Security></s:Header>
        """
        return Data(String(decoding: envelope, as: UTF8.self).replacingOccurrences(of: "<s:Body>", with: header + "<s:Body>").utf8)
    }
}
// SHA-1 χρησιμοποιείται αποκλειστικά για συμβατότητα WS-Security PasswordDigest.
enum SHA1 {
    static func hash(_ data: Data) -> Data {
        var bytes = Array(data)
        let bits = UInt64(bytes.count) * 8
        bytes.append(128)
        while bytes.count % 64 != 56 { bytes.append(0) }
        for shift in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: bits >> shift)) }
        var h: [UInt32] = [0x67452301,0xEFCDAB89,0x98BADCFE,0x10325476,0xC3D2E1F0]
        func rotate(_ x: UInt32, _ n: Int) -> UInt32 { (x << n) | (x >> (32-n)) }
        for offset in stride(from: 0, to: bytes.count, by: 64) {
            var w = [UInt32](repeating: 0, count: 80)
            for i in 0..<16 {
                for j in 0..<4 { w[i] = (w[i] << 8) | UInt32(bytes[offset+i*4+j]) }
            }
            for i in 16..<80 { w[i] = rotate(w[i-3] ^ w[i-8] ^ w[i-14] ^ w[i-16], 1) }
            var a=h[0], b=h[1], c=h[2], d=h[3], e=h[4]
            for i in 0..<80 {
                let f: UInt32
                let k: UInt32
                switch i {
                case 0..<20: f=(b & c) | ((~b) & d); k=0x5A827999
                case 20..<40: f=b ^ c ^ d; k=0x6ED9EBA1
                case 40..<60: f=(b & c) | (b & d) | (c & d); k=0x8F1BBCDC
                default: f=b ^ c ^ d; k=0xCA62C1D6
                }
                let t=rotate(a,5) &+ f &+ e &+ k &+ w[i]
                e=d; d=c; c=rotate(b,30); b=a; a=t
            }
            for (i,v) in [a,b,c,d,e].enumerated() { h[i] = h[i] &+ v }
        }
        return Data(h.flatMap { v in [24,16,8,0].map { UInt8(truncatingIfNeeded: v >> $0) } })
    }
}
