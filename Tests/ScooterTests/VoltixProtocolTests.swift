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
        XCTAssertFalse(telemetry.lightOn)
        XCTAssertEqual(telemetry.batteryPct, 55)
        XCTAssertEqual(telemetry.faultCode, 0)
        XCTAssertEqual(telemetry.speedKmh, 50.6, accuracy: 0.001)
        XCTAssertEqual(telemetry.speedLimitKmh, 25)
        XCTAssertEqual(telemetry.rawQueryCar, payload)
        XCTAssertNil(telemetry.gear)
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

    func testLiveW3MaxMeter1FrameExtractsAndDecodes() {
        // Captured from W3MAX-US over FF61 on 2026-12-28.
        let hex = "1A A1 20 03 12 00 00 00 64 00 00 00 23 00 00 0B 40 22 30 30 01 03 03 2E 14 1F F1"
        var buffer = [UInt8](Voltix.parseHex(hex)!)
        let frames = Voltix.extractFrames(&buffer)
        XCTAssertEqual(frames.count, 1)
        XCTAssertTrue(buffer.isEmpty)
        let payload = Voltix.payload(frames[0])
        XCTAssertEqual(payload.count, 18)

        var telemetry = ScooterTelemetry()
        Voltix.applyQueryCar(payload, to: &telemetry)
        XCTAssertEqual(telemetry.batteryPct, 100)
        XCTAssertEqual(telemetry.faultCode, 0)
        XCTAssertEqual(telemetry.speedKmh, 0, accuracy: 0.001)
        XCTAssertEqual(telemetry.speedLimitKmh, 35)
        XCTAssertEqual(telemetry.rawQueryCar, payload)
        XCTAssertEqual(telemetry.gear, 3)
        XCTAssertNotNil(telemetry.lastUpdate)
    }

    func testLiveW3MaxGearByteMapsZeroThroughThree() {
        // Captured after sending 0x35 for gears 0–3 at rest: payload[10] = 0x08...0x0B.
        for gear in 0...3 {
            var payload = [UInt8](Voltix.parseHex("00 00 00 64 00 00 00 23 00 00 08 40 22 30 30 01 03 03")!)
            payload[10] = UInt8(0x08 + gear)
            var telemetry = ScooterTelemetry()
            Voltix.applyQueryCar(payload, to: &telemetry)
            XCTAssertEqual(telemetry.gear, gear)
        }
    }

    func testLiveW3MaxMeter2FrameDecodesVoltageCurrentAndTemp() {
        // Two real 0x21 pushes; only temperature payload[14] changed (25 -> 26 C).
        let hexA = "1A A1 21 03 12 00 00 22 10 00 00 00 00 60 03 00 00 00 00 19 0F 03 03 AC F0 1F F1"
        let hexB = "1A A1 21 03 12 00 00 22 10 00 00 00 00 60 03 00 00 00 00 1A 0F 03 03 AC 00 1F F1"
        for (hex, temp) in [(hexA, 25.0), (hexB, 26.0)] {
            var buffer = [UInt8](Voltix.parseHex(hex)!)
            let frames = Voltix.extractFrames(&buffer)
            XCTAssertEqual(frames.count, 1)
            let payload = Voltix.payload(frames[0])
            XCTAssertEqual(payload.count, 18)

            var telemetry = ScooterTelemetry()
            Voltix.applyMeter2(payload, to: &telemetry, tempOffset: 14, tempScale: 1.0)
            XCTAssertEqual(telemetry.voltage ?? 0, 41.30, accuracy: 0.001)
            XCTAssertEqual(telemetry.currentA ?? 0, 0, accuracy: 0.001)
            XCTAssertEqual(telemetry.tempC ?? 0, temp, accuracy: 0.001)
            XCTAssertEqual(telemetry.rawMeter2, payload)
        }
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

    func testLightFrameMatchesVoltix114Exactly() {
        let on = [UInt8](Voltix.lightFrame(on: true))
        XCTAssertEqual(Array(on[2..<11]), [0x33, 0x02, 0x06, 0x00, 0xFA, 0x00, 0x00, 0x00, 0x00])
        XCTAssertEqual(Array(on[11..<15]), [0x75, 0xCC, 0x1F, 0xF1])
        XCTAssertTrue(Voltix.crcOK(on))

        let off = [UInt8](Voltix.lightFrame(on: false))
        XCTAssertEqual(Array(off[2..<11]), [0x33, 0x02, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        XCTAssertEqual(Array(off[11..<15]), [0xAD, 0xD8, 0x1F, 0xF1])
        XCTAssertTrue(Voltix.crcOK(off))
    }

    func testLightTelemetryUsesLargeLightBit() {
        var telemetry = ScooterTelemetry()
        var payload = [UInt8](repeating: 0, count: 18)
        payload[0] = 0x08
        Voltix.applyQueryCar(payload, to: &telemetry)
        XCTAssertTrue(telemetry.lightOn)
        payload[0] = 0x00
        Voltix.applyQueryCar(payload, to: &telemetry)
        XCTAssertFalse(telemetry.lightOn)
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

    func testScanFilterIncludesNamedScooterWithoutFF60Advertisement() {
        XCTAssertTrue(ScanFilter.voltixOnly.includes(name: "W3MAX-US", advertisesVoltix: false))
        XCTAssertTrue(ScanFilter.voltixOnly.includes(name: "Unnamed", advertisesVoltix: true))
        XCTAssertFalse(ScanFilter.voltixOnly.includes(name: "S22 E4C8 LE", advertisesVoltix: false))
        XCTAssertFalse(ScanFilter.voltixOnly.includes(name: "", advertisesVoltix: false))
        XCTAssertTrue(ScanFilter.allNamed.includes(name: "S22 E4C8 LE", advertisesVoltix: false))
        XCTAssertFalse(ScanFilter.allNamed.includes(name: "", advertisesVoltix: false))
    }
}
