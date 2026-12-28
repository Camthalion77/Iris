import Foundation
import CLibSRTP

public enum LibSRTPError: Error {
    case initialization, sessionCreation, invalidPacket, protectionFailed
}

public final class LibSRTPContext: SRTPOutboundContext {
    private static let initialized = srtp_init() == srtp_err_status_ok
    private var context: srtp_t?
    private let lock = NSLock()

    public init(configuration: SRTPConfiguration, ssrc: UInt32) throws {
        guard Self.initialized else { throw LibSRTPError.initialization }
        var policy = srtp_policy_t()
        switch configuration.suite {
        case .aes128CMHMACSHA1_80:
            srtp_crypto_policy_set_rtp_default(&policy.rtp)
            srtp_crypto_policy_set_rtcp_default(&policy.rtcp)
        case .aes256CMHMACSHA1_80:
            srtp_crypto_policy_set_aes_cm_256_hmac_sha1_80(&policy.rtp)
            srtp_crypto_policy_set_aes_cm_256_hmac_sha1_80(&policy.rtcp)
        }
        policy.ssrc.type = ssrc_specific
        policy.ssrc.value = ssrc
        policy.window_size = 128
        policy.allow_repeat_tx = 0
        var key = Array(configuration.masterKey + configuration.masterSalt)
        let status = key.withUnsafeMutableBufferPointer { buffer in
            policy.key = buffer.baseAddress
            return srtp_create(&context, &policy)
        }
        guard status == srtp_err_status_ok, context != nil else {
            throw LibSRTPError.sessionCreation
        }
    }

    deinit {
        if let context { _ = srtp_dealloc(context) }
    }

    public func protectRTP(_ packet: Data) throws -> Data {
        try protect(packet, rtcp: false)
    }

    public func protectRTCP(_ packet: Data) throws -> Data {
        try protect(packet, rtcp: true)
    }

    private func protect(_ packet: Data, rtcp: Bool) throws -> Data {
        lock.lock()
        defer { lock.unlock() }
        guard let context, packet.count >= (rtcp ? 8 : 12), packet.count <= 65535 else {
            throw LibSRTPError.invalidPacket
        }
        var bytes = Array(packet)
        bytes.append(contentsOf: repeatElement(UInt8(0), count: 256))
        var length = Int32(packet.count)
        let status = bytes.withUnsafeMutableBytes { raw in
            if rtcp { return srtp_protect_rtcp(context, raw.baseAddress, &length) }
            return srtp_protect(context, raw.baseAddress, &length)
        }
        guard status == srtp_err_status_ok, length >= 0, Int(length) <= bytes.count else {
            throw LibSRTPError.protectionFailed
        }
        return Data(bytes.prefix(Int(length)))
    }
}
