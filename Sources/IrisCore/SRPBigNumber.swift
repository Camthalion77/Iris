import Foundation
import CLibCrypto

enum SRPArithmeticError: Error { case allocation, operation, encoding }

final class SRPBigNumber {
    let pointer: OpaquePointer
    init(_ data: Data) throws {
        guard let p = data.withUnsafeBytes({ BN_bin2bn($0.bindMemory(to: UInt8.self).baseAddress, Int32(data.count), nil) }) else { throw SRPArithmeticError.allocation }
        pointer = p
    }
    private init() throws {
        guard let p = BN_new() else { throw SRPArithmeticError.allocation }
        pointer = p
    }
    deinit { BN_clear_free(pointer) }
    static func group3072() throws -> SRPBigNumber {
        let n = try SRPBigNumber()
        guard BN_get_rfc3526_prime_3072(n.pointer) != nil else { throw SRPArithmeticError.operation }
        return n
    }
    func bytes(width: Int) throws -> Data {
        guard width > 0, width <= 4096 else { throw SRPArithmeticError.encoding }
        var result = Data(count: width)
        let count = result.withUnsafeMutableBytes { BN_bn2binpad(pointer, $0.bindMemory(to: UInt8.self).baseAddress, Int32(width)) }
        guard count == Int32(width) else { throw SRPArithmeticError.encoding }
        return result
    }
    var isZero: Bool { BN_num_bits(pointer) == 0 }
    func modExp(_ exponent: SRPBigNumber, modulus: SRPBigNumber) throws -> SRPBigNumber {
        try operation { result, context in BN_mod_exp_mont_consttime(result, pointer, exponent.pointer, modulus.pointer, context, nil) }
    }
    func modMultiply(_ other: SRPBigNumber, modulus: SRPBigNumber) throws -> SRPBigNumber {
        try operation { result, context in BN_mod_mul(result, pointer, other.pointer, modulus.pointer, context) }
    }
    func modAdd(_ other: SRPBigNumber, modulus: SRPBigNumber) throws -> SRPBigNumber {
        try operation { result, context in BN_mod_add(result, pointer, other.pointer, modulus.pointer, context) }
    }
    func modulo(_ modulus: SRPBigNumber) throws -> SRPBigNumber {
        try operation { result, context in BN_nnmod(result, pointer, modulus.pointer, context) }
    }
    private func operation(_ body: (OpaquePointer, OpaquePointer) -> Int32) throws -> SRPBigNumber {
        guard let context = BN_CTX_new() else { throw SRPArithmeticError.allocation }
        defer { BN_CTX_free(context) }
        let result = try SRPBigNumber()
        guard body(result.pointer, context) == 1 else { throw SRPArithmeticError.operation }
        return result
    }
}
