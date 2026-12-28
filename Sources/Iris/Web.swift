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
        var discovered = Set<URL>()
        let csrf = UUID().uuidString
        let registry = CameraRegistry(directory: URL(fileURLWithPath: ProcessInfo.processInfo.environment["IRIS_DATA_DIR"] ?? "/data"))
        let hap = HAPRuntimeRegistry(directory: URL(fileURLWithPath: ProcessInfo.processInfo.environment["IRIS_DATA_DIR"] ?? "/data").appendingPathComponent("homekit"))
        let enabled = HAPEnabledStore(directory: URL(fileURLWithPath: ProcessInfo.processInfo.environment["IRIS_DATA_DIR"] ?? "/data").appendingPathComponent("homekit"))
        Task.detached {
            do {
                let cameras = try await registry.list()
                for entry in try await enabled.list() {
                    guard let camera = cameras.first(where: { $0.id == entry.id }) else { continue }
                    do {
                        let login = try await registry.login(id: camera.id)
                        let detected = try await HAPCameraDetection.detect(camera: camera, credentials: login)
                        _ = try await hap.enable(camera: camera, credentials: login, ipv4: entry.ipv4, modes: [detected.mode], profile: detected.profile, level: detected.level, audio: Data())
                    } catch { print("Iris: Αποτυχία επαναφοράς HomeKit για " + camera.id.uuidString) }
                }
            } catch { print("Iris: Αδυναμία ανάγνωσης ενεργοποιημένων καμερών.") }
        }
        while true {
            let client = accept(fd, nil, nil)
            guard client >= 0 else { continue }
            serve(client, password: password, discovered: &discovered, registry: registry, hap: hap, enabled: enabled, csrf: csrf)
            _ = close(client)
        }
    }
    static func localIPv4(_ fd: Int32) -> String? {
        var address = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        guard result == 0, address.sin_family == sa_family_t(AF_INET) else { return nil }
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &address.sin_addr, &buffer, socklen_t(buffer.count)) != nil else { return nil }
        let ip = String(cString: buffer)
        return ip.hasPrefix("127.") || ip == "0.0.0.0" ? nil : ip
    }
    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func serve(_ client: Int32, password: String, discovered: inout Set<URL>, registry: CameraRegistry, hap: HAPRuntimeRegistry, enabled: HAPEnabledStore, csrf: String) {
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        _ = setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var bytes = [UInt8](repeating: 0, count: 8192)
        let count = bytes.withUnsafeMutableBytes { recv(client, $0.baseAddress, $0.count, 0) }
        guard count > 0 else { return }
        var received = Data(bytes.prefix(count))
        let separator = Data([13,10,13,10])
        while received.range(of: separator) == nil && received.count < 16384 {
            let n = bytes.withUnsafeMutableBytes { recv(client, $0.baseAddress, $0.count, 0) }
            guard n > 0 else { return }
            received.append(contentsOf: bytes.prefix(n))
        }
        guard let boundary = received.range(of: separator), boundary.lowerBound <= 16384 else { return }
        let headerText = String(decoding: received.prefix(boundary.lowerBound), as: UTF8.self)
        let lengths = headerText.components(separatedBy: "\r\n").filter { $0.lowercased().hasPrefix("content-length:") }
        guard lengths.count <= 1 else { return }
        let length = lengths.first.flatMap { Int($0.dropFirst(15).trimmingCharacters(in: .whitespaces)) } ?? 0
        guard length >= 0, length <= 8192 else { return }
        let end = boundary.upperBound + length
        while received.count < end {
            let n = bytes.withUnsafeMutableBytes { recv(client, $0.baseAddress, $0.count, 0) }
            guard n > 0 else { return }
            received.append(contentsOf: bytes.prefix(n))
        }
        let request = String(decoding: received.prefix(end), as: UTF8.self)
        let formBody = String(decoding: received[boundary.upperBound..<end], as: UTF8.self)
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
        let fields = CameraForm.decode(formBody)
        let scan = request.hasPrefix("POST /scan HTTP/")
        var result = ""
        if scan {
            do {
                let cameras = try DiscoverySocket.scan(seconds: 5)
                discovered = Set(cameras.flatMap { $0.addresses })
                result = "<h2>Απαντήσεις: \(cameras.count)</h2>" + cameras.flatMap { $0.addresses }.map { "<article><p>" + escape($0.absoluteString) + "</p>" + CameraForm.render(endpoint: $0) + "</article>" }.joined()
            } catch { result = "<p>Η αναζήτηση απέτυχε.</p>" }
        }
        if request.hasPrefix("POST /disable-homekit HTTP/"), let fields, fields["csrf"] == csrf,
           let raw = fields["id"], let id = UUID(uuidString: raw) {
            let box = InspectionResult()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                defer { done.signal() }
                do {
                    try await enabled.disable(id: id)
                    await hap.stop(id: id)
                    box.set("<p>Η αυτόματη ενεργοποίηση HomeKit απενεργοποιήθηκε. Η σύζευξη διατηρείται. Για νέα ενεργοποίηση απαιτείται προσωρινά επανεκκίνηση Iris.</p>")
                } catch { box.set("<p>Αποτυχία απενεργοποίησης HomeKit.</p>") }
            }
            result = done.wait(timeout: .now() + 10) == .success ? box.get() : "<p>Υπέρβαση χρόνου.</p>"
        }
        if request.hasPrefix("POST /enable-homekit HTTP/"), let fields, fields["csrf"] == csrf,
           let raw = fields["id"], let id = UUID(uuidString: raw),
           let ip = localIPv4(client) {
            let box = InspectionResult()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                defer { done.signal() }
                do {
                    guard let camera = try await registry.list().first(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
                    let login = try await registry.login(id: id)
                    let detected = try await HAPCameraDetection.detect(camera: camera, credentials: login)
                    let identity = try await hap.enable(camera: camera, credentials: login, ipv4: ip, modes: [detected.mode], profile: detected.profile, level: detected.level, audio: Data())
                    do { try await enabled.enable(.init(id: id, ipv4: ip)) }
                    catch { await hap.stop(id: id); throw error }
                    box.set("<h2>Δοκιμαστική εκκίνηση HomeKit</h2><p>Κωδικός σύζευξης: <strong>" + escape(identity.setupCode) + "</strong></p><p>Η εκκίνηση ζητήθηκε. Δεν έχει επιβεβαιωθεί η σύνδεση.</p>")
                } catch { box.set("<p>Αποτυχία ενεργοποίησης HomeKit.</p>") }
            }
            result = done.wait(timeout: .now() + 60) == .success ? box.get() : "<p>Υπέρβαση χρόνου.</p>"
        }
        if request.hasPrefix("POST /test-rtsp HTTP/"), let fields, fields["csrf"] == csrf,
           let raw = fields["id"], let id = UUID(uuidString: raw) {
            let box = InspectionResult()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                do {
                    guard let camera = try await registry.list().first(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
                    let login = try await registry.login(id: id)
                    let description = try RTSPClient(endpoint: camera.streamEndpoint, credentials: login).describe()
                    let tracks = description.tracks.map { track in
                        let codecs = track.codecs.sorted { $0.key < $1.key }.map { $0.value }.joined(separator: ", ")
                        return "<p>" + escape(track.media == "video" ? "Εικόνα" : track.media == "audio" ? "Ήχος" : track.media) + ": " + escape(codecs.isEmpty ? "Μη δηλωμένος codec" : codecs) + "</p>"
                    }.joined()
                    box.set("<h2>Επιτυχής έλεγχος RTSP</h2>" + tracks)
                } catch { box.set("<p>Αποτυχία ελέγχου RTSP ή πιστοποίησης.</p>") }
                done.signal()
            }
            result = done.wait(timeout: .now() + 40) == .success ? box.get() : "<p>Υπέρβαση χρόνου RTSP.</p>"
        }
        if request.hasPrefix("POST /test-video HTTP/"), let fields, fields["csrf"] == csrf,
           let raw = fields["id"], let id = UUID(uuidString: raw) {
            let box = InspectionResult()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                defer { done.signal() }
                do {
                    guard let camera = try await registry.list().first(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
                    let login = try await registry.login(id: id)
                    let stream = try RTSPVideoStream(endpoint: camera.streamEndpoint, credentials: login)
                    defer { try? stream.stop() }
                    try stream.start()
                    let deadline = ProcessInfo.processInfo.systemUptime + 8
                    var count = 0, bytes = 0, keys = 0
                    while ProcessInfo.processInfo.systemUptime < deadline && count < 60 {
                        if let unit = try stream.nextAccessUnit() {
                            count += 1
                            bytes += unit.annexB.count
                            if unit.isKeyframe { keys += 1 }
                        }
                    }
                    box.set("<h2>Δοκιμή λήψης H.264</h2><p>Μονάδες εικόνας: \(count) · Bytes: \(bytes) · Keyframes: \(keys)</p>" + (count > 0 ? "<p>Ελήφθησαν δεδομένα εικόνας.</p>" : "<p>Δεν ελήφθησαν ολοκληρωμένες μονάδες.</p>"))
                } catch { box.set("<p>Η δοκιμή ζωντανής μετάδοσης απέτυχε.</p>") }
            }
            result = done.wait(timeout: .now() + 55) == .success ? box.get() : "<p>Υπέρβαση χρόνου δοκιμής.</p>"
        }
        if request.hasPrefix("POST /remove HTTP/"), let fields, fields["csrf"] == csrf,
           let raw = fields["id"], let id = UUID(uuidString: raw) {
            let box = InspectionResult()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                do {
                    guard await hap.status(id: id) == nil else { throw CocoaError(.fileWriteUnknown) }
                    try await registry.remove(id: id)
                    box.set("<p>Η κάμερα διαγράφηκε.</p>")
                } catch { box.set("<p>Η διαγραφή απέτυχε.</p>") }
                done.signal()
            }
            done.wait()
            result = box.get()
        }
        if request.hasPrefix("POST /add HTTP/"), let fields, fields["csrf"] == csrf,
           let raw = fields["endpoint"], let endpoint = URL(string: raw), discovered.contains(endpoint),
           let token = fields["profile"], let username = fields["username"], let secret = fields["password"],
           !username.isEmpty, !secret.isEmpty {
            let box = InspectionResult()
            let done = DispatchSemaphore(value: 0)
            Task.detached {
                do {
                    let info = try await CameraInspection.inspect(endpoint: endpoint, credentials: ONVIFCredentials(username: username, password: secret))
                    guard let index = info.profiles.firstIndex(of: token), info.streams.indices.contains(index) else { throw ONVIFClientError.invalidResponse }
                    let stream = info.streams[index]
                    guard stream.host?.lowercased() == endpoint.host?.lowercased() else { throw ONVIFClientError.invalidEndpoint }
                    var clean = URLComponents(url: stream, resolvingAgainstBaseURL: false)
                    clean?.user = nil; clean?.password = nil
                    guard let url = clean?.url else { throw ONVIFClientError.invalidEndpoint }
                    let model = [info.information["Manufacturer"], info.information["Model"]].compactMap { $0 }.joined(separator: " ")
                    _ = try await registry.add(name: model.isEmpty ? "Κάμερα" : model, device: endpoint, stream: url, login: StoredCameraCredentials(username: username, password: secret))
                    box.set("<p>Η κάμερα αποθηκεύτηκε.</p>")
                } catch { box.set("<p>Η προσθήκη απέτυχε.</p>") }
                done.signal()
            }
            done.wait()
            result = box.get()
        }
        if request.hasPrefix("POST /inspect HTTP/") {
            if let fields = CameraForm.decode(formBody),
               let raw = fields["endpoint"], let endpoint = URL(string: raw), discovered.contains(endpoint),
               let username = fields["username"], let secret = fields["password"],
               !username.isEmpty, !secret.isEmpty {
                let credentials = ONVIFCredentials(username: username, password: secret)
                let task = Task.detached { () -> String in
                    do {
                        let info = try await CameraInspection.inspect(endpoint: endpoint, credentials: credentials)
                        let model = [info.information["Manufacturer"], info.information["Model"]].compactMap { $0 }.joined(separator: " ")
                        return "<h2>" + escape(model) + "</h2><p>Διαθέσιμα προφίλ: " + String(info.profiles.count) + "</p>" + zip(info.profiles, info.streams).map { profile, stream in
                            var safe = URLComponents(url: stream, resolvingAgainstBaseURL: false)
                            safe?.user = nil; safe?.password = nil; safe?.query = nil; safe?.fragment = nil
                            let detail = info.details.first { $0.token == profile }
                            var specs: [String] = []
                            if let w = detail?.width, let h = detail?.height { specs.append("\(w) × \(h)") }
                            if let codec = detail?.codec { specs.append(codec) }
                            if let fps = detail?.frameRate { specs.append("\(fps) FPS") }
                            if let bitrate = detail?.bitrate { specs.append("\(bitrate) kbps") }
                            if let audio = detail?.audioCodec { specs.append("Ήχος: " + audio) }
                            let title = detail?.name ?? profile
                            let addForm = "<form method=\"post\" action=\"/add\"><input type=\"hidden\" name=\"csrf\" value=\"" + escape(csrf) + "\"><input type=\"hidden\" name=\"endpoint\" value=\"" + escape(endpoint.absoluteString) + "\"><input type=\"hidden\" name=\"profile\" value=\"" + escape(profile) + "\"><p><input name=\"username\" autocomplete=\"username\" placeholder=\"Χρήστης κάμερας\" required></p><p><input type=\"password\" name=\"password\" autocomplete=\"current-password\" placeholder=\"Κωδικός κάμερας\" required></p><button>Προσθήκη κάμερας</button></form>"
                            let status = await hap.status(id: camera.id)
                    let pairing = try? await hap.pairingInfo(id: camera.id)
                    let disableForm = "<form method=\"post\" action=\"/disable-homekit\"><input type=\"hidden\" name=\"csrf\" value=\"" + escape(csrf) + "\"><input type=\"hidden\" name=\"id\" value=\"" + camera.id.uuidString + "\"><button>Απενεργοποίηση HomeKit</button></form>"
                    let homekitStatus = status.map { state in "<p>HomeKit: " + (state.failed ? "Σφάλμα" : state.ready ? "Σε λειτουργία" : "Εκκίνηση ή διακοπή") + "</p>" } ?? ""
                    let pairingStatus = pairing.map { info in
                        if info.paired { return "<p>Έχει συζευχθεί.</p>" }
                        let qr = info.payload.flatMap { LocalQRCode.imageURI($0) }.map { "<p><img width=\"222\" height=\"222\" alt=\"QR σύζευξης HomeKit\" src=\"" + escape($0) + "\"></p>" } ?? ""
                        return "<p>Κωδικός σύζευξης: <strong>" + escape(info.code) + "</strong></p>" + qr
                    } ?? ""
                    articles.append("<article><strong>" + escape(title) + "</strong><p>" + escape(profile) + "</p><p>" + escape(specs.isEmpty ? "Δεν δηλώθηκαν χαρακτηριστικά" : specs.joined(separator: " · ")) + "</p><p>" + escape(safe?.string ?? "RTSP") + "</p>" + addForm + "</article>"
                        }.joined()
                    } catch { return "<p>Αποτυχία επικοινωνίας ή πιστοποίησης ONVIF.</p>" }
                }
                let box = InspectionResult()
                let semaphore = DispatchSemaphore(value: 0)
                Task.detached { box.set(await task.value); semaphore.signal() }
                if semaphore.wait(timeout: .now() + 45) == .success { result = box.get() }
                else { task.cancel(); result = "<p>Υπέρβαση χρόνου σύνδεσης.</p>" }
            } else { result = "<p>Μη έγκυρα στοιχεία ή μη εντοπισμένη κάμερα.</p>" }
        }
        let saved = InspectionResult()
        let ready = DispatchSemaphore(value: 0)
        Task.detached {
            do {
                let cameras = try await registry.list()
                var articles: [String] = []
                for camera in cameras {
                    let homekitForm = "<form method=\"post\" action=\"/enable-homekit\"><input type=\"hidden\" name=\"csrf\" value=\"" + escape(csrf) + "\"><input type=\"hidden\" name=\"id\" value=\"" + camera.id.uuidString + "\"><h3>Πειραματική σύνδεση HomeKit</h3><p>Αυτόματη αναγνώριση παραμέτρων εικόνας μέσω ONVIF και RTSP. Πειραματική λειτουργία χωρίς ήχο.</p><button>Ενεργοποίηση HomeKit</button></form>"
                    return "<article><strong>" + escape(camera.name) + "</strong><p>" + escape(camera.streamEndpoint.host ?? "") + "</p>" + homekitStatus + pairingStatus + (status == nil ? homekitForm : disableForm) + "<form method=\"post\" action=\"/test-rtsp\"><input type=\"hidden\" name=\"csrf\" value=\"" + escape(csrf) + "\"><input type=\"hidden\" name=\"id\" value=\"" + camera.id.uuidString + "\"><button>Έλεγχος σύνδεσης RTSP</button></form><form method=\"post\" action=\"/test-video\"><input type=\"hidden\" name=\"csrf\" value=\"" + escape(csrf) + "\"><input type=\"hidden\" name=\"id\" value=\"" + camera.id.uuidString + "\"><button>Δοκιμή ζωντανής μετάδοσης</button></form><form method=\"post\" action=\"/remove\"><input type=\"hidden\" name=\"csrf\" value=\"" + escape(csrf) + "\"><input type=\"hidden\" name=\"id\" value=\"" + camera.id.uuidString + "\"><label><input type=\"checkbox\" required> Επιβεβαίωση διαγραφής</label> <button>Διαγραφή</button></form></article>")
                }
                saved.set(articles.isEmpty ? "<p>Δεν υπάρχουν αποθηκευμένες κάμερες.</p>" : articles.joined())
            } catch { saved.set("<p>Αδυναμία ανάγνωσης αποθηκευμένων καμερών.</p>") }
            ready.signal()
        }
        let cameraList = ready.wait(timeout: .now() + 3) == .success ? saved.get() : "<p>Υπέρβαση χρόνου ανάγνωσης.</p>"
        let html = """
        <!doctype html><html lang="el"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Iris</title><style>body{font:17px system-ui;background:#142533;color:#eef6fa;max-width:760px;margin:60px auto;padding:24px}button{background:#35b8ad;color:#10242e;border:0;border-radius:10px;padding:14px;font:inherit;cursor:pointer}input{font:inherit;max-width:100%;padding:8px;border-radius:6px;border:1px solid #718491}article{border-top:1px solid #718491;margin-top:20px;padding-top:12px}section{background:#203747;padding:24px;border-radius:16px;overflow-wrap:anywhere}</style><h1>◉ Iris</h1><p>Κάθε συμβατή κάμερα στο HomeKit.</p><section><h2>Οι κάμερές μου</h2>\(cameraList)</section><section><h2>Αναζήτηση καμερών</h2><form method="post" action="/scan"><button>Αναζήτηση ONVIF</button></form>\(result)</section><p>Δοκιμαστική έκδοση — πειραματική υποστήριξη HomeKit. Μόνο για έμπιστο τοπικό δίκτυο.</p></html>
        """
        let body = Data(html.utf8)
        let response = Data("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nContent-Security-Policy: default-src 'none'; img-src data:; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'\r\n\r\n".utf8) + body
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

private final class InspectionResult: @unchecked Sendable {
    private let lock = NSLock()
    private var value = ""
    func set(_ text: String) { lock.lock(); defer { lock.unlock() }; value = text }
    func get() -> String { lock.lock(); defer { lock.unlock() }; return value }
}
