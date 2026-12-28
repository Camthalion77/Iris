import Foundation
import XCTest
@testable import IrisCore

final class VideoTests: XCTestCase {
    private func packet(_ sequence: UInt16, _ payload: [UInt8], marker: Bool = false) throws -> RTPPacket {
        let header: [UInt8] = [128, marker ? 224 : 96, UInt8(sequence >> 8), UInt8(truncatingIfNeeded: sequence), 0,0,0,1,0,0,0,2]
        return try XCTUnwrap(RTPPacket.parse(Data(header + payload)))
    }
    func testFragmentation() throws {
        var decoder = H264Depacketizer()
        XCTAssertTrue(decoder.consume(try packet(1, [0x7c,0x85,1,2])).isEmpty)
        XCTAssertEqual(decoder.consume(try packet(2, [0x7c,0x45,3,4])), [Data([0x65,1,2,3,4])])
    }
    func testMissingFragment() throws {
        var decoder = H264Depacketizer()
        _ = decoder.consume(try packet(1, [0x7c,0x85,1]))
        XCTAssertTrue(decoder.consume(try packet(3, [0x7c,0x45,2])).isEmpty)
    }
    func testInterleaved() throws {
        var decoder = RTSPWireDecoder()
        try decoder.append(Data([36,0,0,3,1]))
        XCTAssertNil(try decoder.next())
        try decoder.append(Data([2,3]))
        guard case .interleaved(let frame)? = try decoder.next() else { return XCTFail("Missing frame") }
        XCTAssertEqual(frame.payload, Data([1,2,3]))
    }
    func testAccessUnit() throws {
        var assembler = H264AccessUnitAssembler()
        let unit = try XCTUnwrap(assembler.consume(packet(1,[0x65,1],marker: true)))
        XCTAssertTrue(unit.isKeyframe)
        XCTAssertEqual(unit.annexB, Data([0,0,0,1,0x65,1]))
    }
}
