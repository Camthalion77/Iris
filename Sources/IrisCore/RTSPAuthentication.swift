import Foundation

public enum RTSPAuthentication {
    public static func basic(username: String, password: String) -> String? {
        guard !username.contains(":"), !username.contains(where: { $0.isNewline }), !password.contains(where: { $0.isNewline }) else { return nil }
        return "Basic " + Data((username + ":" + password).utf8).base64EncodedString()
    }
    public static func digestParameters(_ challenge: String) -> [String: String]? {
        guard challenge.lowercased().hasPrefix("digest ") else { return nil }
        let pattern = #"\s*([A-Za-z0-9_-]+)\s*=\s*(?:"((?:[^"\\]|\\.)*)"|([^,\s]+))\s*(?:,|$)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let input = String(challenge.dropFirst(7))
        let ns = input as NSString
        var result: [String: String] = [:]
        var offset = 0
        while offset < ns.length {
            guard let match = regex.firstMatch(in: input, options: [.anchored], range: NSRange(location: offset, length: ns.length - offset)) else { return nil }
            let key = ns.substring(with: match.range(at: 1)).lowercased()
            let quoted = match.range(at: 2)
            let value = quoted.location != NSNotFound ? ns.substring(with: quoted).replacingOccurrences(of: #"\\(.)"#, with: "$1", options: .regularExpression) : ns.substring(with: match.range(at: 3))
            guard result[key] == nil else { return nil }
            result[key] = value
            offset = NSMaxRange(match.range)
        }
        guard result["realm"] != nil, result["nonce"] != nil else { return nil }
        return result
    }
}
