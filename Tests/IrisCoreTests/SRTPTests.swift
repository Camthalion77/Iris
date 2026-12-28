import Foundation
import XCTest
@testable import IrisCore

final class SRTPTests: XCTestCase {
    func testProtection() throws {
        for suite in [SRTPCryptoSuite.aes128CMHMACSHA1_80, .aes256CMHMACSHA1_80] {
            let config = try SRTPConfiguration(suite: suite, masterKey: Data(repeating: 42, count: suite.keyLength), masterSalt: Data(repeating: 17, count: 14))
            let context = try LibSRTPContext(configuration: config, ssrc: 2)
            let packet = Data([128,99,0,1,0,0,0,1,0,0,0,2,1,2,3,4])
            let protected = try context.protectRTP(packet)
            XCTAssertEqual(protected.count, packet.count + 10)
            XCTAssertEqual(protected.prefix(12), packet.prefix(12))
            XCTAssertNotEqual(protected.dropFirst(12).prefix(4), packet.dropFirst(12))
            XCTAssertThrowsError(try context.protectRTP(packet))
            let report = Data([128,201,0,1,0,0,0,2])
            XCTAssertEqual(try context.protectRTCP(report).count, report.count + 14)
        }
    }
    func testInvalidKey() {
        XCTAssertThrowsError(try SRTPConfiguration(suite: .aes128CMHMACSHA1_80, masterKey: Data(), masterSalt: Data(repeating: 0, count: 14)))
    }
}
