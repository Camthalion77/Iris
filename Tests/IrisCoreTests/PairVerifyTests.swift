import Foundation
import XCTest
@testable import IrisCore

final class PairVerifyTests: XCTestCase {
    func testVerifyAndChannel() throws {
        let accessory = HomeKitSigningIdentity()
        let controller = HomeKitSigningIdentity()
        let client = HomeKitEphemeralKey()
        let server = HAPPairVerify(identity: accessory, accessoryID: "02:00:00:00:00:01")
        let response = try server.begin(peerPublicKey: client.publicKey)
        let serverKey = try XCTUnwrap(response.first { $0.type == 3 }?.value)
        let encrypted = try XCTUnwrap(response.first { $0.type == 5 }?.value)
        let key = try client.derive(peerPublicKey: serverKey, salt: "Pair-Verify-Encrypt-Salt", info: "Pair-Verify-Encrypt-Info")
        let inner = try TLV8.decode(HomeKitSessionCrypto.open(encrypted, key: key, nonce: HomeKitSessionCrypto.nonce(label: "PV-Msg02")))
        let accessoryID = try XCTUnwrap(inner.first { $0.type == 1 }?.value)
        let signature = try XCTUnwrap(inner.first { $0.type == 10 }?.value)
        XCTAssertTrue(HomeKitSigningIdentity.verify(signature: signature, message: serverKey + accessoryID + client.publicKey, publicKey: accessory.publicKey))
        let id = Data("test-controller".utf8)
        let proof = try controller.signature(for: client.publicKey + id + serverKey)
        let message = try HomeKitSessionCrypto.seal(TLV8.encode([.init(type: 1, value: id), .init(type: 10, value: proof)]), key: key, nonce: HomeKitSessionCrypto.nonce(label: "PV-Msg03"))
        let (identifier, channel) = try server.finish(encrypted: message, controllers: [.init(identifier: "test-controller", publicKey: controller.publicKey, administrator: true)])
        XCTAssertEqual(identifier, "test-controller")
        let read = try client.derive(peerPublicKey: serverKey, salt: "Control-Salt", info: "Control-Read-Encryption-Key")
        let write = try client.derive(peerPublicKey: serverKey, salt: "Control-Salt", info: "Control-Write-Encryption-Key")
        let peer = HAPControlChannel(readKey: read, writeKey: write)
        let payload = Data(repeating: 42, count: 2500)
        let frames = try peer.encode(payload)
        XCTAssertTrue(try channel.receive(Data(frames.prefix(5))).isEmpty)
        XCTAssertEqual(try channel.receive(Data(frames.dropFirst(5))), payload)
        XCTAssertEqual(try peer.receive(channel.encode(payload)), payload)
        XCTAssertThrowsError(try server.finish(encrypted: message, controllers: []))
    }
}
