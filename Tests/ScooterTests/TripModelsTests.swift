import XCTest
@testable import Scooter

final class TripModelsTests: XCTestCase {

    private func sample(lat: Double?, lon: Double?, speed: Double = 0, battery: Int = 100) -> TripSample {
        TripSample(timestamp: Date(timeIntervalSince1970: 0), latitude: lat, longitude: lon, speedKmh: speed, batteryPct: battery)
    }

    func testDistanceForOneThousandthOfLatitude() {
        let trip = TripRecord(
            id: UUID(),
            startedAt: Date(timeIntervalSince1970: 0),
            endedAt: Date(timeIntervalSince1970: 60),
            scooterName: "Test",
            samples: [sample(lat: 40.0, lon: -111.0), sample(lat: 40.001, lon: -111.0)]
        )
        // One thousandth of a degree of latitude is roughly 111 m.
        XCTAssertEqual(trip.distanceMeters, 111.2, accuracy: 1.0)
    }

    func testDistanceIsZeroWithoutCoordinates() {
        let trip = TripRecord(
            id: UUID(),
            startedAt: Date(),
            endedAt: Date(),
            scooterName: nil,
            samples: [sample(lat: nil, lon: nil), sample(lat: 40.0, lon: -111.0)]
        )
        XCTAssertEqual(trip.distanceMeters, 0)
    }

    func testSpeedStatsIgnoreStoppedSamplesForAverage() {
        let trip = TripRecord(
            id: UUID(),
            startedAt: Date(timeIntervalSince1970: 0),
            endedAt: Date(timeIntervalSince1970: 90),
            scooterName: nil,
            samples: [
                sample(lat: 40.0, lon: -111.0, speed: 0),
                sample(lat: 40.0001, lon: -111.0, speed: 10),
                sample(lat: 40.0002, lon: -111.0, speed: 20),
            ]
        )
        XCTAssertEqual(trip.maxSpeedKmh, 20)
        XCTAssertEqual(trip.averageSpeedKmh, 15, accuracy: 0.001)
        XCTAssertEqual(trip.duration, 90)
    }

    func testAverageSpeedIsZeroWhenNeverMoving() {
        let trip = TripRecord(
            id: UUID(), startedAt: Date(), endedAt: Date(), scooterName: nil,
            samples: [sample(lat: nil, lon: nil, speed: 0)]
        )
        XCTAssertEqual(trip.averageSpeedKmh, 0)
        XCTAssertEqual(trip.maxSpeedKmh, 0)
    }

    func testAppleMapsURLIncludesStartAndEnd() throws {
        let trip = TripRecord(
            id: UUID(), startedAt: Date(), endedAt: Date(), scooterName: nil,
            samples: [sample(lat: 40.0, lon: -111.0), sample(lat: 40.001, lon: -111.002)]
        )
        let url = try XCTUnwrap(trip.appleMapsURL())
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(values["saddr"], "40.0,-111.0")
        XCTAssertEqual(values["daddr"], "40.001,-111.002")
        XCTAssertEqual(values["dirflg"], "w")
    }

    func testAppleMapsURLNilWithoutCoordinates() {
        let trip = TripRecord(
            id: UUID(), startedAt: Date(), endedAt: Date(), scooterName: nil,
            samples: [sample(lat: nil, lon: nil)]
        )
        XCTAssertNil(trip.appleMapsURL())
    }

    func testTripFormatting() {
        XCTAssertEqual(TripFormatting.distance(250), "250 m")
        XCTAssertEqual(TripFormatting.distance(1500), "1.50 km")
        XCTAssertEqual(TripFormatting.duration(61), "1:01")
        XCTAssertEqual(TripFormatting.duration(3661), "1:01:01")
    }

    func testRideStartRequiresConnectedScooter() {
        XCTAssertTrue(RideStartPolicy.canBeginRide(isConnected: true))
        XCTAssertFalse(RideStartPolicy.canBeginRide(isConnected: false))
    }

    func testDashboardPhoneSpeedPreference() {
        XCTAssertEqual(DashboardUnits.primarySpeed(kmh: 25, preferMiles: false), "25.0")
        XCTAssertEqual(DashboardUnits.primarySpeed(kmh: 25, preferMiles: true), "15.5")
        XCTAssertEqual(DashboardUnits.secondarySpeed(kmh: 25, preferMiles: false), "15.5")
        XCTAssertEqual(DashboardUnits.secondarySpeed(kmh: 25, preferMiles: true), "25.0")
        XCTAssertEqual(DashboardUnits.limitLabel(kmh: 25, preferMiles: false), "Limit 25 km/h")
        XCTAssertEqual(DashboardUnits.limitLabel(kmh: 25, preferMiles: true), "Limit 16 mph")
        XCTAssertTrue(DashboardUnits.accessibilitySpeed(kmh: 25, preferMiles: true).contains("miles per hour"))
    }

    func testTripRecordCodableRoundTrip() throws {
        let trip = TripRecord(
            id: UUID(), startedAt: Date(timeIntervalSince1970: 100), endedAt: Date(timeIntervalSince1970: 200),
            scooterName: "W3", samples: [sample(lat: 40.0, lon: -111.0, speed: 12, battery: 80)]
        )
        let data = try JSONEncoder().encode(trip)
        let decoded = try JSONDecoder().decode(TripRecord.self, from: data)
        XCTAssertEqual(decoded, trip)
    }
}
