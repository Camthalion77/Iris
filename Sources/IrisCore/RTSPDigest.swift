import Foundation

public enum RTSPDigest {
    public static func authorization(challenge: String, request: RTSPRequest, username: String, password: String, nonceCount: UInt32 = 1, cnonce: String = UUID().uuidString) -> String? {
        guard let p = RTSPAuthentication.digestParameters(challenge),
              let realm = p["realm"], let nonce = p["nonce"], nonceCount > 0 else { return nil }
        let algorithm = (p["algorithm"] ?? "MD5").lowercased()
        guard ["md5", "md5-sess"].contains(algorithm) else { return nil }
        let qop = p["qop"]?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        guard qop == nil || qop?.contains("auth") == true else { return nil }
        let uri = request.endpoint.absoluteString
        let nc = String(format: "%08x", nonceCount)
        var ha1 = LegacyMD5.hex(username + ":" + realm + ":" + password)
        if algorithm == "md5-sess" { ha1 = LegacyMD5.hex(ha1 + ":" + nonce + ":" + cnonce) }
        let ha2 = LegacyMD5.hex(request.method.rawValue + ":" + uri)
        let response = qop == nil
            ? LegacyMD5.hex(ha1 + ":" + nonce + ":" + ha2)
            : LegacyMD5.hex([ha1, nonce, nc, cnonce, "auth", ha2].joined(separator: ":"))
        func quote(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        var fields = ["username=" + quote(username), "realm=" + quote(realm), "nonce=" + quote(nonce), "uri=" + quote(uri), "response=" + quote(response), "algorithm=" + (algorithm == "md5" ? "MD5" : "MD5-sess")]
        if let opaque = p["opaque"] { fields.append("opaque=" + quote(opaque)) }
        if qop != nil { fields += ["qop=auth", "nc=" + nc, "cnonce=" + quote(cnonce)] }
        else if algorithm == "md5-sess" { fields.append("cnonce=" + quote(cnonce)) }
        let header = "Digest " + fields.joined(separator: ", ")
        guard !header.contains(where: { $0.isNewline }) else { return nil }
        return header
    }
}
