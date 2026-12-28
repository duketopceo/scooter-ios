import CoreLocation
import XCTest
@testable import Scooter

final class PackAnalyticsTests: XCTestCase {
    func testOldTripSampleJSONDecodesWithoutElectricalFields() throws {
        let json = """
        [{"timestamp":0,"latitude":null,"longitude":null,"speedKmh":12.5,"batteryPct":88}]
        """
        let samples = try JSONDecoder().decode([TripSample].self, from: Data(json.utf8))
        XCTAssertEqual(samples.count, 1)
        XCTAssertEqual(samples[0].batteryPct, 88)
        XCTAssertNil(samples[0].voltageV)
        XCTAssertNil(samples[0].currentA)
        XCTAssertNil(samples[0].tempC)
        XCTAssertNil(samples[0].gear)
    }

    func testEnergyIntegratesVoltageTimesCurrentAndBatteryRate() {
        let samples = [
            TripSample(timestamp: Date(timeIntervalSince1970: 0), latitude: nil, longitude: nil, speedKmh: 0, batteryPct: 90, voltageV: 40, currentA: 5, tempC: 20),
            TripSample(timestamp: Date(timeIntervalSince1970: 10), latitude: nil, longitude: nil, speedKmh: 0, batteryPct: 88, voltageV: 39, currentA: 5, tempC: 24),
            TripSample(timestamp: Date(timeIntervalSince1970: 20), latitude: nil, longitude: nil, speedKmh: 0, batteryPct: 85, voltageV: 38, currentA: 5, tempC: 26),
        ]
        let summary = PackAnalytics.summary(samples)
        XCTAssertEqual(summary.startPct, 90)
        XCTAssertEqual(summary.endPct, 85)
        XCTAssertEqual(summary.deltaPct, -5)
        XCTAssertEqual(summary.duration, 20, accuracy: 0.001)
        XCTAssertEqual(summary.signedEnergyWh ?? 0, 1.0833, accuracy: 0.001)
        XCTAssertEqual(summary.averagePowerW ?? 0, 195, accuracy: 0.01)
        XCTAssertEqual(summary.activeEnergySeconds, 20, accuracy: 0.001)
        XCTAssertEqual(summary.avgCurrentA ?? 0, 5, accuracy: 0.001)
        XCTAssertEqual(summary.peakAbsCurrentA ?? 0, 5, accuracy: 0.001)
        XCTAssertEqual(summary.avgTempC ?? 0, 23.333, accuracy: 0.001)
        XCTAssertEqual(summary.minTempC, 20)
        XCTAssertEqual(summary.maxTempC, 26)
        XCTAssertEqual(summary.percentChangePerHour ?? 0, -900, accuracy: 0.01)
    }

    func testEnergySkipsDisconnectedGapsLongerThan30Seconds() {
        let samples = [
            TripSample(timestamp: Date(timeIntervalSince1970: 0), latitude: nil, longitude: nil, speedKmh: 0, batteryPct: 90, voltageV: 40, currentA: 2),
            TripSample(timestamp: Date(timeIntervalSince1970: 10), latitude: nil, longitude: nil, speedKmh: 0, batteryPct: 90, voltageV: 40, currentA: 2),
            TripSample(timestamp: Date(timeIntervalSince1970: 110), latitude: nil, longitude: nil, speedKmh: 0, batteryPct: 90, voltageV: 40, currentA: 2),
            TripSample(timestamp: Date(timeIntervalSince1970: 120), latitude: nil, longitude: nil, speedKmh: 0, batteryPct: 90, voltageV: 40, currentA: 2),
        ]
        let summary = PackAnalytics.summary(samples)
        XCTAssertEqual(summary.activeEnergySeconds, 20, accuracy: 0.001)
        XCTAssertEqual(summary.signedEnergyWh ?? 0, 40 * 2 * 20 / 3600, accuracy: 0.001)
    }

    func testSessionClassificationAndStorageThreshold() {
        let start = Date(timeIntervalSince1970: 1000)
        func sample(_ offset: TimeInterval, _ pct: Int, voltage: Double? = nil, current: Double? = nil) -> EnergySample {
            EnergySample(timestamp: start.addingTimeInterval(offset), batteryPct: pct, voltageV: voltage, currentA: current, tempC: 25, speedKmh: 0, gear: 3)
        }
        let charging = EnergySession(id: UUID(), startedAt: start, endedAt: start.addingTimeInterval(300), samples: [sample(0, 50, voltage: 38), sample(300, 55, voltage: 40)])
        XCTAssertEqual(charging.inferredKind, .charging)
        XCTAssertTrue(charging.isWorthSaving)

        let discharging = EnergySession(id: UUID(), startedAt: start, endedAt: start.addingTimeInterval(300), samples: [sample(0, 80), sample(300, 75)])
        XCTAssertEqual(discharging.inferredKind, .discharging)
        XCTAssertTrue(discharging.isWorthSaving)

        let idle = EnergySession(id: UUID(), startedAt: start, endedAt: start.addingTimeInterval(300), samples: [sample(0, 100), sample(300, 100)])
        XCTAssertEqual(idle.inferredKind, .idle)
        XCTAssertFalse(idle.isWorthSaving)

        let continuous = stride(from: 0.0, through: 60.0, by: 10.0).map { sample($0, 100, voltage: 41, current: 1) }
        let unclear = EnergySession(id: UUID(), startedAt: start, endedAt: start.addingTimeInterval(60), samples: continuous)
        XCTAssertEqual(unclear.inferredKind, .unclear)
        XCTAssertTrue(unclear.isWorthSaving)
    }

    func testEnergyStoreRoundTripAndDelete() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("energy-store-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = EnergyStore(fileURL: url)
        let start = Date(timeIntervalSince1970: 5000)
        let session = EnergySession(
            id: UUID(), startedAt: start, endedAt: start.addingTimeInterval(600),
            samples: [
                EnergySample(timestamp: start, batteryPct: 40, voltageV: 37, currentA: 2, tempC: 22, speedKmh: 0, gear: 3),
                EnergySample(timestamp: start.addingTimeInterval(600), batteryPct: 47, voltageV: 39, currentA: 2, tempC: 24, speedKmh: 0, gear: 3),
            ]
        )
        store.upsert(session)
        XCTAssertEqual(store.sessions.count, 1)

        let reloaded = EnergyStore(fileURL: url)
        XCTAssertEqual(reloaded.sessions, [session])

        reloaded.delete(id: session.id)
        XCTAssertTrue(reloaded.sessions.isEmpty)
        let emptyReload = EnergyStore(fileURL: url)
        XCTAssertTrue(emptyReload.sessions.isEmpty)
    }

    func testTripBatteryDropPerKmUsesGPSDistance() {
        let a = TripSample(timestamp: Date(timeIntervalSince1970: 0), latitude: 0, longitude: 0, speedKmh: 0, batteryPct: 100)
        let b = TripSample(timestamp: Date(timeIntervalSince1970: 1), latitude: 0, longitude: 0.01, speedKmh: 0, batteryPct: 90)
        let trip = TripRecord(id: UUID(), startedAt: a.timestamp, endedAt: b.timestamp, scooterName: "W3 Max", samples: [a, b])
        XCTAssertEqual(trip.batteryDropPct, 10)
        let km = trip.distanceMeters / 1000
        XCTAssertEqual(trip.percentDropPerKm ?? 0, 10 / km, accuracy: 0.001)
    }
}
