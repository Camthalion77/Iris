import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public enum HAPTCPConnection {
    // Owns the accepted descriptor. One task per connection.
    public static func run(socket fd: Int32, router: HAPPairingRouter, accessory: HAPAccessory? = nil, camera: HAPCameraService? = nil, registry: HAPCameraSessionRegistry? = nil) async {
        defer { _ = close(fd) }
        var timeout = timeval(tv_sec: 15, tv_usec: 0)
        _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        _ = setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        #if !os(Linux)
        var one: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        #endif
        var decoder = HAPHTTPDecoder()
        var secure = false
        var bytes = [UInt8](repeating: 0, count: 8192)
        do {
            while !Task.isCancelled {
                let count = bytes.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
                guard count > 0 else { return }
                let incoming = Data(bytes.prefix(count))
                let plain = secure ? try await router.decrypt(incoming) : incoming
                try decoder.append(plain)
                while let request = try decoder.next() {
                    if secure {
                        print("Iris HAP: \(request.method) \(request.path.split(separator: "?").first ?? "")")
                        let body: Data
                        let status: String
                        if request.method == "GET", request.path == "/accessories", let accessory {
                            body = try accessory.json(camera: camera)
                            status = "200 OK"
                        } else if request.method == "GET", request.path.hasPrefix("/characteristics?"), let accessory {
                            let controller = await router.authenticatedController()
                            var endpoints: Data?
                            if let controller, let registry { endpoints = await registry.response(controller: controller) }
                            let result = try HAPCharacteristics.read(path: request.path, accessory: accessory, camera: camera, endpointResponse: endpoints)
                            body = result.body
                            status = result.status
                        } else if request.method == "PUT", request.path == "/characteristics", accessory != nil {
                            let controller = await router.authenticatedController()
                            let peer = ipv4(fd, peer: true)
                            let local = ipv4(fd, peer: false)
                            let result = try await HAPCharacteristicWrite.handle(request.body) { item in
                                guard let registry, let controller, let peer, let local else { return -70404 }
                                print("Iris HAP: write iid=\(item.iid)")
                                do {
                                    switch try HAPCameraCommand.parse(item) {
                                    case .setup(let endpoints):
                                        guard case .string(let encoded)? = item.value, let data = Data(base64Encoded: encoded), endpoints.address == peer else { return -70410 }
                                        _ = try await registry.setup(data, controller: controller, peer: peer, localAddress: local)
                                    case .select(let selection):
                                        try await registry.select(selection, controller: controller)
                                    case .active(let active):
                                        // This runtime represents an enabled camera. Accept idempotent activation.
                                        guard active else { return -70404 }
                                        print("Iris HAP: camera activation accepted")
                                    }
                                    print("Iris HAP: write accepted iid=\(item.iid)")
                                    return 0
                                } catch HAPStreamStateError.busy { print("Iris HAP: stream busy"); return -70403 }
                                catch { print("Iris HAP: write rejected iid=\(item.iid), error=\(type(of: error))"); return -70410 }
                            }
                            body = result.body
                            status = result.status
                        } else {
                            body = Data("{\"status\":-70409}".utf8)
                            status = "404 Not Found"
                        }
                        let response = Data("HTTP/1.1 \(status)\r\nContent-Type: application/hap+json\r\nContent-Length: \(body.count)\r\n\r\n".utf8) + body
                        guard sendAll(fd, try await router.encrypt(response)) else { return }
                    } else {
                        guard request.method == "POST", request.path == "/pair-setup" || request.path == "/pair-verify" else { return }
                        let response = try await router.pairing(path: request.path, body: request.body)
                        guard sendAll(fd, response) else { return }
                        if await router.authenticatedController() != nil {
                            secure = true
                            decoder = HAPHTTPDecoder()
                            break
                        }
                    }
                }
            }
        } catch { print("Iris HAP: connection error \(type(of: error))"); return }
    }
    private static func ipv4(_ fd: Int32, peer: Bool) -> String? {
        var address = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                peer ? getpeername(fd, $0, &length) : getsockname(fd, $0, &length)
            }
        }
        guard result == 0, address.sin_family == sa_family_t(AF_INET) else { return nil }
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &address.sin_addr, &buffer, socklen_t(buffer.count)) != nil else { return nil }
        return String(cString: buffer)
    }
    private static func sendAll(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return true }
            var offset = 0
            while offset < bytes.count {
                #if os(Linux)
                let n = send(fd, base.advanced(by: offset), bytes.count - offset, Int32(MSG_NOSIGNAL))
                #else
                let n = send(fd, base.advanced(by: offset), bytes.count - offset, 0)
                #endif
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { return false }
                offset += n
            }
            return true
        }
    }
}
