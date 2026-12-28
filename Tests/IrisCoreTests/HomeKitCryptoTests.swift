import Foundation
import XCTest
@testable import IrisCore

final class HomeKitCryptoTests: XCTestCase {
    func testSignature() throws {
        let identity = HomeKitSigningIdentity()
        let message = Data("Iris".utf8)
        let signature = try identity.signature(for: message)
        XCTAssertTrue(HomeKitSigningIdentity.verify(signature: signature, message: message, publicKey: identity.publicKey))
        XCTAssertFalse(HomeKitSigningIdentity.verify(signature: signature, message: Data("other".utf8), publicKey: identity.publicKey))
    }
    func testSession() throws {
        let a = HomeKitEphemeralKey()
        let b = HomeKitEphemeralKey()
        let ka = try a.derive(peerPublicKey: b.publicKey, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info")
        let kb = try b.derive(peerPublicKey: a.publicKey, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info")
        let nonce = try HomeKitSessionCrypto.nonce(label: "PV-Msg02")
        let message = Data("Iris".utf8)
        let encrypted = try HomeKitSessionCrypto.seal(message, key: ka, nonce: nonce)
        XCTAssertEqual(try HomeKitSessionCrypto.open(encrypted, key: kb, nonce: nonce), message)
        var corrupted = encrypted
        corrupted[corrupted.startIndex] ^= 1
        XCTAssertThrowsError(try HomeKitSessionCrypto.open(corrupted, key: kb, nonce: nonce))
    }
    func testTLV() throws {
        let entries = [TLV8Entry(type: 3, value: Data(repeating: 7, count: 600)), TLV8Entry(type: 6, value: Data([2]))]
        XCTAssertEqual(try TLV8.decode(TLV8.encode(entries)), entries)
        XCTAssertThrowsError(try TLV8.decode(Data([3,5,1])))
    }
}
