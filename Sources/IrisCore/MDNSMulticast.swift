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

    // Initial responder: multicast questions only, with bounded response rate.
    public func serve(service: HAPAdvertisement, hostname: String, ipv4: String, shouldStop: () -> Bool, refresh: (() -> HAPAdvertisement?)? = nil) throws {
        var current = service
        var packet = try MDNSPacket.announcement(current, hostname: hostname, ipv4: ipv4)
        var goodbye = try MDNSPacket.announcement(current, hostname: hostname, ipv4: ipv4, goodbye: true)
        try announce(packet)
        defer { try? announce(goodbye) }
        var lastSent = ProcessInfo.processInfo.systemUptime
        var nextRefresh = lastSent + 60
        var bytes = [UInt8](repeating: 0, count: 9000)
        while !shouldStop() {
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, 250)
            if ready < 0 {
                if errno == EINTR { continue }
                throw MDNSSocketError.socket
            }
            if descriptor.revents & Int16(POLLERR | POLLHUP | POLLNVAL) != 0 { throw MDNSSocketError.socket }
            var matched = false
            if ready > 0 && descriptor.revents & Int16(POLLIN) != 0 {
                let count = bytes.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, Int32(MSG_DONTWAIT)) }
                if count > 0, let questions = MDNSQuery.parse(Data(bytes.prefix(count))) {
                    matched = questions.contains { !$0.unicastRequested && MDNSQuery.matches($0, service: service, hostname: hostname) }
                }
            }
            let now = ProcessInfo.processInfo.systemUptime
            if let updated = refresh?(), updated.records != current.records {
                current = updated
                packet = try MDNSPacket.announcement(current, hostname: hostname, ipv4: ipv4)
                goodbye = try MDNSPacket.announcement(current, hostname: hostname, ipv4: ipv4, goodbye: true)
                try announce(packet)
                lastSent = now
                nextRefresh = now + 60
            }
            if now >= nextRefresh || (matched && now - lastSent >= 1) {
                try announce(packet)
                lastSent = now
                nextRefresh = now + 60
            }
        }
    }
}
