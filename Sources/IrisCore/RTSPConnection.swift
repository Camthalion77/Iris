import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

public enum RTSPConnectionError: Error {
    case connection, transport, sequence, closed
}

// Use from a single task or thread; requests are serialized.
public final class RTSPConnection {
    private var fd: Int32 = -1
    private var decoder = RTSPWireDecoder()
    private var pending: [RTSPInterleavedFrame] = []
    public init(endpoint: URL) throws {
        guard endpoint.scheme?.lowercased() == "rtsp", let host = endpoint.host,
              (1...65535).contains(endpoint.port ?? 554) else { throw RTSPError.invalidEndpoint }
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        #if os(Linux)
        hints.ai_socktype = Int32(SOCK_STREAM.rawValue)
        #else
        hints.ai_socktype = SOCK_STREAM
        #endif
        var addresses: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(endpoint.port ?? 554), &hints, &addresses) == 0 else { throw RTSPConnectionError.connection }
        defer { if let addresses { freeaddrinfo(addresses) } }
        var next = addresses
        while let entry = next {
            let a = entry.pointee
            next = a.ai_next
            let candidate = socket(a.ai_family, a.ai_socktype, a.ai_protocol)
            guard candidate >= 0 else { continue }
            let flags = fcntl(candidate, F_GETFL, 0)
            guard flags >= 0, fcntl(candidate, F_SETFL, flags | O_NONBLOCK) == 0 else { _ = close(candidate); continue }
            let result = connect(candidate, a.ai_addr, a.ai_addrlen)
            var connected = result == 0
            if !connected && errno == EINPROGRESS {
                var p = pollfd(fd: candidate, events: Int16(POLLOUT), revents: 0)
                if poll(&p, 1, 5000) > 0 {
                    var error: Int32 = 0
                    var size = socklen_t(MemoryLayout<Int32>.size)
                    connected = getsockopt(candidate, SOL_SOCKET, SO_ERROR, &error, &size) == 0 && error == 0
                }
            }
            guard connected, fcntl(candidate, F_SETFL, flags) == 0 else { _ = close(candidate); continue }
            var timeout = timeval(tv_sec: 5, tv_usec: 0)
            _ = setsockopt(candidate, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            _ = setsockopt(candidate, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            #if !os(Linux)
            var one: Int32 = 1
            _ = setsockopt(candidate, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
            #endif
            fd = candidate
            break
        }
        guard fd >= 0 else { throw RTSPConnectionError.connection }
    }
    public func nextFrame() throws -> RTSPInterleavedFrame {
        guard fd >= 0 else { throw RTSPConnectionError.closed }
        if !pending.isEmpty { return pending.removeFirst() }
        var bytes = [UInt8](repeating: 0, count: 8192)
        let deadline = ProcessInfo.processInfo.systemUptime + 15
        while ProcessInfo.processInfo.systemUptime < deadline {
            if let message = try decoder.next() {
                switch message {
                case .interleaved(let frame): return frame
                case .response: throw RTSPConnectionError.sequence
                }
            }
            let n = bytes.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
            guard n > 0 else { throw RTSPConnectionError.transport }
            try decoder.append(Data(bytes.prefix(n)))
        }
        throw RTSPConnectionError.transport
    }
    deinit { if fd >= 0 { _ = close(fd) } }
    public func exchange(_ request: RTSPRequest, authorization: String? = nil) throws -> RTSPResponse {
        guard fd >= 0 else { throw RTSPConnectionError.closed }
        do {
            try request.encoded(authorization: authorization).withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { throw RTSPConnectionError.transport }
                var offset = 0
                while offset < raw.count {
                    #if os(Linux)
                    let n = send(fd, base.advanced(by: offset), raw.count - offset, Int32(MSG_NOSIGNAL))
                    #else
                    let n = send(fd, base.advanced(by: offset), raw.count - offset, 0)
                    #endif
                    guard n > 0 else { throw RTSPConnectionError.transport }
                    offset += n
                }
            }
            var bytes = [UInt8](repeating: 0, count: 8192)
            let deadline = ProcessInfo.processInfo.systemUptime + 15
            while ProcessInfo.processInfo.systemUptime < deadline {
                while let message = try decoder.next() {
                    switch message {
                    case .response(let response):
                        guard response.sequence == request.sequence else { throw RTSPConnectionError.sequence }
                        return response
                    case .interleaved(let frame):
                        guard pending.count < 128 else { throw RTSPConnectionError.transport }
                        pending.append(frame)
                    }
                }
                let n = bytes.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
                guard n > 0 else { throw RTSPConnectionError.transport }
                try decoder.append(Data(bytes.prefix(n)))
            }
            throw RTSPConnectionError.transport
        } catch {
            _ = close(fd)
            fd = -1
            throw error
        }
    }
}
