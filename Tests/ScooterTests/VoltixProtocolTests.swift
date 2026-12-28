import XCTest
@testable import Scooter

final class VoltixProtocolTests: XCTestCase {

    func testCRC16ModbusKnownVector() {
        // Standard CRC-16/MODBUS check value for ASCII "123456789".
        XCTAssertEqual(Voltix.crc16Modbus(Array("123456789".utf8)), 0x4B37)
    }

    func testFrameStructureAndCRC() {
        let frame = [UInt8](Voltix.gearFrame(2))
        XCTAssertEqual(frame[0], 0x1A)
        XCTAssertEqual(frame[1], 0xA1)
        XCTAssertEqual(frame[2], Voltix.Cmd.gear.rawValue)
        XCTAssertEqual(frame[3], 2)
        XCTAssertEqual(frame[4], 1)
        XCTAssertEqual(frame[5], 2)
        XCTAssertEqual(frame[frame.count - 2], 0x1F)
        XCTAssertEqual(frame[frame.count - 1], 0xF1)
        XCTAssertTrue(Voltix.crcOK(frame))
    }

    func testCRCDetectsTampering() {
        var frame = [UInt8](Voltix.gearFrame(1))
        XCTAssertTrue(Voltix.crcOK(frame))
        frame[5] ^= 0xFF
        XCTAssertFalse(Voltix.crcOK(frame))
    }

    func testCRCBigEndianFrameStillValidates() {
        let frame = [UInt8](Voltix.frame(0x33, param: 2, payload: [0x01], crcBigEndian: true))
        XCTAssertTrue(Voltix.crcOK(frame))
    }

    func testShortFramesAreRejected() {
        XCTAssertFalse(Voltix.crcOK([]))
        XCTAssertFalse(Voltix.crcOK([0x1A, 0xA1, 0x35, 0x02, 0x01]))
        XCTAssertEqual(Voltix.payload([0x1A, 0xA1]), [])
    }

    func testExtractFramesSplitsAcrossNotifications() {
        let frame = [UInt8](Voltix.connectFrame())
        var buffer = Array(frame.prefix(3))
        XCTAssertTrue(Voltix.extractFrames(&buffer).isEmpty)
        buffer += Array(frame.dropFirst(3))
        let frames = Voltix.extractFrames(&buffer)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames[0], frame)
        XCTAssertTrue(buffer.isEmpty)
    }

    func testExtractFramesReturnsJoinedFrames() {
        let a = [UInt8](Voltix.heartbeatFrame())
        let b = [UInt8](Voltix.lockFrame())
        var buffer = a + b
        let frames = Voltix.extractFrames(&buffer)
        XCTAssertEqual(frames, [a, b])
        XCTAssertTrue(buffer.isEmpty)
    }

    func testExtractFramesDropsLeadingNoise() {
        let frame = [UInt8](Voltix.heartbeatFrame())
        var buffer: [UInt8] = [0x00, 0xFF, 0x12] + frame
        XCTAssertEqual(Voltix.extractFrames(&buffer), [frame])
    }

    func testApplyQueryCarDecodesTelemetry() {
        var telemetry = ScooterTelemetry()
        let payload: [UInt8] = [0x01, 0x00, 0x00, 55, 0xFA, 0x00, 0x00, 25, 0x01]
        Voltix.applyQueryCar(payload, to: &telemetry)
        XCTAssertEqual(telemetry.lightFlags, 0x01)
        XCTAssertTrue(telemetry.lightOn)
        XCTAssertEqual(telemetry.batteryPct, 55)
        XCTAssertEqual(telemetry.faultCode, 0)
        XCTAssertEqual(telemetry.speedKmh, 50.6, accuracy: 0.001)
        XCTAssertEqual(telemetry.speedLimitKmh, 25)
        XCTAssertEqual(telemetry.rawQueryCar, payload)
        XCTAssertNotNil(telemetry.lastUpdate)
    }

    func testApplyQueryCarIgnoresOutOfRangeValues() {
        var telemetry = ScooterTelemetry()
        telemetry.batteryPct = 42
        // Battery byte 200 is invalid; speed-limit byte 90 is outside 1..<80.
        let payload: [UInt8] = [0x00, 0x00, 0x07, 200, 0x64, 0x00, 0x00, 90, 0x00]
        Voltix.applyQueryCar(payload, to: &telemetry)
        XCTAssertEqual(telemetry.batteryPct, 42)
        XCTAssertNil(telemetry.speedLimitKmh)
        XCTAssertEqual(telemetry.faultCode, 7)
        XCTAssertEqual(telemetry.speedKmh, 10.0, accuracy: 0.001)
    }

    func testApplyQueryCarShortPayloadDoesNotCrash() {
        var telemetry = ScooterTelemetry()
        Voltix.applyQueryCar([0x01, 0x02], to: &telemetry)
        XCTAssertEqual(telemetry.rawQueryCar, [0x01, 0x02])
        XCTAssertEqual(telemetry.batteryPct, 0)
    }

    func testApplyMeter2DecodesExperimentalFields() {
        var telemetry = ScooterTelemetry()
        // voltage raw 4200 -> 42.00 V; current raw 150 -> 1.50 A; temp byte 250 -> 25.0 C.
        var payload = [UInt8](repeating: 0, count: 12)
        payload[2] = 0x68; payload[3] = 0x10
        payload[4] = 0x96; payload[5] = 0x00
        payload[11] = 250
        Voltix.applyMeter2(payload, to: &telemetry)
        XCTAssertEqual(telemetry.voltage ?? 0, 42.0, accuracy: 0.001)
        XCTAssertEqual(telemetry.currentA ?? 0, 1.5, accuracy: 0.001)
        XCTAssertEqual(telemetry.tempC ?? 0, 25.0, accuracy: 0.001)
    }

    func testUnlockFrameCarriesPassword() {
        let frame = [UInt8](Voltix.unlockFrame(password: "12" + "34"))
        XCTAssertEqual(frame[2], Voltix.Cmd.lock.rawValue)
        XCTAssertEqual(frame[4], 5)
        XCTAssertEqual(Array(frame[5..<10]), [0x00, 1, 2, 3, 4])
        XCTAssertTrue(Voltix.crcOK(frame))
    }

    func testUnlockFrameRejectsMalformedPassword() {
        let frame = [UInt8](Voltix.unlockFrame(password: "12" + "a4"))
        XCTAssertEqual(frame[4], 1)
        XCTAssertEqual(Array(frame[5..<6]), [0x00])
        XCTAssertTrue(Voltix.crcOK(frame))
    }

    func testParseHex() {
        XCTAssertEqual(Voltix.parseHex("1A A1 33 02 01"), [0x1A, 0xA1, 0x33, 0x02, 0x01])
        XCTAssertEqual(Voltix.parseHex("1aa1330201"), [0x1A, 0xA1, 0x33, 0x02, 0x01])
        XCTAssertNil(Voltix.parseHex(""))
        XCTAssertNil(Voltix.parseHex("1A A"))
    }

    func testCandidateBuildersNeverUseForbiddenCommands() {
        var candidates: [Candidate] = []
        candidates += Candidate.lightOn()
        candidates += Candidate.speedLimit(25)
        candidates += Candidate.cruiseOn(gear: 1)
        candidates += Candidate.queryCar()
        XCTAssertFalse(candidates.isEmpty)
        for candidate in candidates {
            let bytes = [UInt8](candidate.frame)
            XCTAssertGreaterThanOrEqual(bytes.count, 9)
            XCTAssertFalse(Voltix.forbidden.contains(bytes[2]), "Forbidden command in \(candidate.label)")
            XCTAssertTrue(Voltix.crcOK(bytes))
        }
    }

    func testForbiddenCommandsIncludeBindAndReset() {
        for cmd: UInt8 in [0x3A, 0x42, 0x43, 0x91, 0x92, 0x93] {
            XCTAssertTrue(Voltix.forbidden.contains(cmd))
        }
    }

    func testLikelyW3MaxNameHeuristics() {
        XCTAssertTrue(ScooterIdentity.likelyW3Max(advertisedName: "W3MAX-13795"))
        XCTAssertTrue(ScooterIdentity.likelyW3Max(advertisedName: "voltix"))
        XCTAssertFalse(ScooterIdentity.likelyW3Max(advertisedName: "Headphones"))
    }
}
