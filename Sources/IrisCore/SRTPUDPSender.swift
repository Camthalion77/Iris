import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public enum SRTPUDPError: Error { case socket, address, bind, connect, send }
public final class SRTPUDPSender {
    private let fd: Int32
    private let crypto: any SRTPOutboundContext
    public let localPort: UInt16
    public init(localAddress: String, peerAddress: String, peerPort: UInt16, crypto: any SRTPOutboundContext) throws {
        guard peerPort != 0 else { throw SRTPUDPError.address }
        #if os(Linux)
        let socketFD = socket(AF_INET, Int32(SOCK_DGRAM.rawValue), 0)
        #else
        let socketFD = socket(AF_INET, SOCK_DGRAM, 0)
        #endif
        guard socketFD >= 0 else { throw SRTPUDPError.socket }
        var success = false
        defer { if !success { _ = close(socketFD) } }
        var local = sockaddr_in()
        local.sin_family = sa_family_t(AF_INET)
        guard localAddress.withCString({ inet_pton(AF_INET, $0, &local.sin_addr) }) == 1 else { throw SRTPUDPError.address }
        let bound = withUnsafePointer(to: &local) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0 else { throw SRTPUDPError.bind }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let named = withUnsafeMutablePointer(to: &local) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(socketFD, $0, &length) }
        }
        guard named == 0 else { throw SRTPUDPError.socket }
        var peer = sockaddr_in()
        peer.sin_family = sa_family_t(AF_INET)
        peer.sin_port = peerPort.bigEndian
        guard peerAddress.withCString({ inet_pton(AF_INET, $0, &peer.sin_addr) }) == 1 else { throw SRTPUDPError.address }
        let connected = withUnsafePointer(to: &peer) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard connected == 0 else { throw SRTPUDPError.connect }
        self.fd = socketFD
        self.localPort = UInt16(bigEndian: local.sin_port)
        self.crypto = crypto
        success = true
    }
    deinit { _ = close(fd) }
    public func sendRTP(_ packet: Data) throws { try transmit(crypto.protectRTP(packet)) }
    public func sendRTCP(_ packet: Data) throws { try transmit(crypto.protectRTCP(packet)) }
    private func transmit(_ packet: Data) throws {
        guard packet.count <= 65507 else { throw SRTPUDPError.send }
        let sent = packet.withUnsafeBytes { send(fd, $0.baseAddress, $0.count, Int32(MSG_DONTWAIT)) }
        guard sent == packet.count else { throw SRTPUDPError.send }
    }
}
