import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public enum DiscoverySocket {
    public static func scan(seconds: Int = 3) throws -> [DiscoveryResponse] {
        #if os(Linux)
        let fd = socket(AF_INET, Int32(SOCK_DGRAM.rawValue), 0)
        #else
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        #endif
        guard fd >= 0 else { throw POSIXError(.EIO) }
        defer { _ = close(fd) }
        var target = sockaddr_in()
        target.sin_family = sa_family_t(AF_INET)
        target.sin_port = ONVIFDiscovery.port.bigEndian
        _ = ONVIFDiscovery.multicastAddress.withCString { inet_pton(AF_INET, $0, &target.sin_addr) }
        let data = ONVIFDiscovery.probe()
        let sent = data.withUnsafeBytes { bytes in
            withUnsafePointer(to: &target) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(fd, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard sent == data.count else { throw POSIXError(.EIO) }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(max(1, min(seconds, 15))))
        var results: [DiscoveryResponse] = []
        var seen = Set<URL>()
        var buffer = [UInt8](repeating: 0, count: 65535)
        while clock.now < deadline {
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, 100)
            if ready < 0 { if errno == EINTR { continue }; throw POSIXError(.EIO) }
            guard ready > 0, descriptor.revents & Int16(POLLIN) != 0 else { continue }
            let count = buffer.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
            guard count > 0, let response = DiscoveryResponse.parse(Data(buffer.prefix(count))) else { continue }
            if response.addresses.contains(where: { !seen.contains($0) }) {
                seen.formUnion(response.addresses)
                results.append(response)
            }
        }
        return results
    }
}
