import XCTest
@testable import Scooter

final class ScooterReconnectPolicyTests: XCTestCase {
    func testConnectTimeoutIsLongerThanOneRetry() {
        XCTAssertEqual(ScooterReconnectPolicy.connectTimeout, 15)
        XCTAssertGreaterThan(ScooterReconnectPolicy.connectTimeout, 1)
    }

    func testBackoffStartsAtOneSecondAndDoubles() {
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: 1), 1)
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: 2), 2)
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: 3), 4)
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: 6), 30)
    }

    func testBackoffCapsAtThirtySeconds() {
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: 7), 30)
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: 60), 30)
    }

    func testAutoConnectAdoptsFirstW3MaxWithoutFavorite() {
        let id = UUID()
        XCTAssertTrue(AutoConnectPolicy.shouldConnect(
            identifier: id, target: nil, autoConnectEnabled: true,
            isConnected: false, isConnecting: false,
            advertisesVoltix: false, likelyW3Max: true, debugAutoConnect: false
        ))
    }

    func testAutoConnectNeverAdoptsUnrelatedBLEDevice() {
        XCTAssertFalse(AutoConnectPolicy.shouldConnect(
            identifier: UUID(), target: nil, autoConnectEnabled: true,
            isConnected: false, isConnecting: false,
            advertisesVoltix: false, likelyW3Max: false, debugAutoConnect: false
        ))
    }

    func testSavedTargetWinsOverAnotherW3() {
        let saved = UUID()
        XCTAssertFalse(AutoConnectPolicy.shouldConnect(
            identifier: UUID(), target: saved, autoConnectEnabled: true,
            isConnected: false, isConnecting: false,
            advertisesVoltix: true, likelyW3Max: true, debugAutoConnect: false
        ))
        XCTAssertTrue(AutoConnectPolicy.shouldConnect(
            identifier: saved, target: saved, autoConnectEnabled: true,
            isConnected: false, isConnecting: false,
            advertisesVoltix: false, likelyW3Max: true, debugAutoConnect: false
        ))
    }

    func testAutoConnectCanBeDisabled() {
        XCTAssertFalse(AutoConnectPolicy.shouldConnect(
            identifier: UUID(), target: nil, autoConnectEnabled: false,
            isConnected: false, isConnecting: false,
            advertisesVoltix: true, likelyW3Max: true, debugAutoConnect: false
        ))
    }

    func testBackoffTreatsNonPositiveAttemptAsFirst() {
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: 0), 1)
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: -3), 1)
    }
}
