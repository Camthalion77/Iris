import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public enum MDNSSocketError: Error { case socket, option, bind, address, send }
public final class MDNSMulticast {
    private let fd: Int32
    private var destination: sockaddr_in
    public init(interface: String) throws {
        #if os(Linux)
        let socketFD = socket(AF_INET, Int32(SOCK_DGRAM.rawValue), 0)
        #else
        let socketFD = socket(AF_INET, SOCK_DGRAM, 0)
        #endif
        guard socketFD >= 0 else { throw MDNSSocketError.socket }
        var success = false
        defer { if !success { _ = close(socketFD) } }
        var local = in_addr()
        var group = in_addr()
        guard interface.withCString({ inet_pton(AF_INET, $0, &local) }) == 1,
              inet_pton(AF_INET, "224.0.0.251", &group) == 1 else { throw MDNSSocketError.address }
        var reuse: Int32 = 1
        guard setsockopt(socketFD, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size)) == 0 else { throw MDNSSocketError.option }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(5353).bigEndian
        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard result == 0 else { throw MDNSSocketError.bind }
        var membership = ip_mreq(imr_multiaddr: group, imr_interface: local)
        var ttl: UInt8 = 255
        guard setsockopt(socketFD, Int32(IPPROTO_IP), IP_ADD_MEMBERSHIP, &membership, socklen_t(MemoryLayout<ip_mreq>.size)) == 0,
              setsockopt(socketFD, Int32(IPPROTO_IP), IP_MULTICAST_IF, &local, socklen_t(MemoryLayout<in_addr>.size)) == 0,
              setsockopt(socketFD, Int32(IPPROTO_IP), IP_MULTICAST_TTL, &ttl, 1) == 0 else { throw MDNSSocketError.option }
        addr.sin_addr = group
        self.destination = addr
        self.fd = socketFD
        success = true
    }
    deinit { _ = close(fd) }
    public func announce(_ packet: Data) throws {
        var target = destination
        let count = packet.withUnsafeBytes { bytes in
            withUnsafePointer(to: &target) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(fd, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard count == packet.count else { throw MDNSSocketError.send }
    }
}
