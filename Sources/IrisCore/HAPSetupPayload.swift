import Foundation

public enum HAPSetupPayload {
    public static func uri(identity: HomeKitIdentity) -> String? {
        let digits = identity.setupCode.replacingOccurrences(of: "-", with: "")
        guard digits.utf8.count == 8, digits.utf8.allSatisfy({ (48...57).contains($0) }),
              let code = UInt64(digits), code < (1 << 27),
              identity.setupID.utf8.count == 4,
              identity.setupID.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) }) else { return nil }
        // Version 0, reserved 0, category 17 (IP camera), IP transport flag.
        var payload = code | (UInt64(2) << 27) | (UInt64(17) << 31)
        let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var encoded = ""
        for _ in 0..<9 {
            encoded.insert(alphabet[Int(payload % 36)], at: encoded.startIndex)
            payload /= 36
        }
        guard payload == 0 else { return nil }
        return "X-HM://" + encoded + identity.setupID
    }
}
