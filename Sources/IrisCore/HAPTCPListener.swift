import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public enum HAPListenerError: Error { case socket, bind, listen, address }
public enum HAPTCPListener {
    public static func run(address: String = "0.0.0.0", port: UInt16, setupCode: String, accessoryID: String, signingKey: URL, store: HomeKitPairingStore, accessory: HAPAccessory? = nil, camera: HAPCameraService? = nil, registry: HAPCameraSessionRegistry? = nil, onReady: () -> Void = {}, shouldStop: () -> Bool = { false }) throws {
        #if os(Linux)
        let fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        guard fd >= 0 else { throw HAPListenerError.socket }
        defer { _ = close(fd) }
        var reuse: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard address.withCString({ inet_pton(AF_INET, $0, &addr.sin_addr) }) == 1 else { throw HAPListenerError.address }
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0 else { throw HAPListenerError.bind }
        guard listen(fd, 16) == 0 else { throw HAPListenerError.listen }
        let slots = DispatchSemaphore(value: 16)
        onReady()
        while !shouldStop() {
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, 250)
            if ready < 0 {
                if errno == EINTR { continue }
                throw HAPListenerError.socket
            }
            if descriptor.revents & Int16(POLLERR | POLLHUP | POLLNVAL) != 0 { throw HAPListenerError.socket }
            guard ready > 0, descriptor.revents & Int16(POLLIN) != 0 else { continue }
            let client = accept(fd, nil, nil)
            if client < 0 {
                if errno == EINTR { continue }
                throw HAPListenerError.socket
            }
            guard slots.wait(timeout: .now()) == .success else { _ = close(client); continue }
            let router = HAPPairingRouter(setupCode: setupCode, accessoryID: accessoryID, signingKey: signingKey, store: store)
            Task.detached {
                defer { slots.signal() }
                await HAPTCPConnection.run(socket: client, router: router, accessory: accessory, camera: camera, registry: registry)
            }
        }
    }
}
