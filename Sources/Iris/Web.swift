import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif
import IrisCore

enum Web {
    static func run() throws {
        guard let password = ProcessInfo.processInfo.environment["IRIS_ADMIN_PASSWORD"], password.utf8.count >= 16 else {
            print("Iris: Ορίστε IRIS_ADMIN_PASSWORD με τουλάχιστον 16 χαρακτήρες.")
            throw POSIXError(.EACCES)
        }
        #if os(Linux)
        let fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        guard fd >= 0 else { throw POSIXError(.EIO) }
        defer { _ = close(fd) }
        var reuse: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(8787).bigEndian
        let bindHost = ProcessInfo.processInfo.environment["IRIS_BIND_ADDRESS"] ?? "0.0.0.0"
        guard bindHost.withCString({ inet_pton(AF_INET, $0, &address.sin_addr) }) == 1 else {
            throw POSIXError(.EINVAL)
        }
        let status = withUnsafePointer(to: &address) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard status == 0, listen(fd, 16) == 0 else { throw POSIXError(.EIO) }
        print("Iris: \(bindHost):8787")
        while true {
            let client = accept(fd, nil, nil)
            guard client >= 0 else { continue }
            serve(client, password: password)
            _ = close(client)
        }
    }
    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func serve(_ client: Int32, password: String) {
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        _ = setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var bytes = [UInt8](repeating: 0, count: 8192)
        let count = bytes.withUnsafeMutableBytes { recv(client, $0.baseAddress, $0.count, 0) }
        guard count > 0 else { return }
        let request = String(decoding: bytes.prefix(count), as: UTF8.self)
        let expected = Data(("iris:" + password).utf8).base64EncodedString()
        let headers = request.components(separatedBy: "\r\n\r\n").first ?? ""
        let authorized = headers.components(separatedBy: "\r\n").contains { line in
            let parts = line.split(separator: ":", maxSplits: 1)
            return parts.count == 2 && parts[0].lowercased() == "authorization" && parts[1].trimmingCharacters(in: .whitespaces) == "Basic " + expected
        }
        guard authorized else {
            let response = Data("HTTP/1.1 401 Unauthorized\r\nWWW-Authenticate: Basic realm=\"Iris\", charset=\"UTF-8\"\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
            response.withUnsafeBytes { raw in
                #if os(Linux)
                _ = send(client, raw.baseAddress, raw.count, Int32(MSG_NOSIGNAL))
                #else
                _ = send(client, raw.baseAddress, raw.count, 0)
                #endif
            }
            return
        }
        let scan = request.hasPrefix("POST /scan HTTP/")
        var result = ""
        if scan {
            do {
                let cameras = try DiscoverySocket.scan(seconds: 5)
                result = "<h2>Απαντήσεις: \(cameras.count)</h2>" + cameras.flatMap { $0.addresses }.map { "<article><p>" + escape($0.absoluteString) + "</p>" + CameraForm.render(endpoint: $0) + "</article>" }.joined()
            } catch { result = "<p>Η αναζήτηση απέτυχε.</p>" }
        }
        if request.hasPrefix("POST /inspect HTTP/") { result = "<p>Ο έλεγχος σύνδεσης δεν είναι ακόμη διαθέσιμος.</p>" }
        let html = """
        <!doctype html><html lang="el"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Iris</title><style>body{font:17px system-ui;background:#142533;color:#eef6fa;max-width:760px;margin:60px auto;padding:24px}button{background:#35b8ad;color:#10242e;border:0;border-radius:10px;padding:14px;font:inherit;cursor:pointer}input{font:inherit;max-width:100%;padding:8px;border-radius:6px;border:1px solid #718491}article{border-top:1px solid #718491;margin-top:20px;padding-top:12px}section{background:#203747;padding:24px;border-radius:16px;overflow-wrap:anywhere}</style><h1>◉ Iris</h1><p>Κάθε συμβατή κάμερα στο HomeKit.</p><section><h2>Αναζήτηση καμερών</h2><form method="post" action="/scan"><button>Αναζήτηση ONVIF</button></form>\(result)</section><p>Δοκιμαστική έκδοση — χωρίς σύνδεση HomeKit. Μόνο για έμπιστο τοπικό δίκτυο.</p></html>
        """
        let body = Data(html.utf8)
        let response = Data("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nContent-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'\r\n\r\n".utf8) + body
        response.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            while offset < raw.count {
                #if os(Linux)
                let n = send(client, base.advanced(by: offset), raw.count - offset, Int32(MSG_NOSIGNAL))
                #else
                let n = send(client, base.advanced(by: offset), raw.count - offset, 0)
                #endif
                if n <= 0 { break }
                offset += n
            }
        }
    }
}
