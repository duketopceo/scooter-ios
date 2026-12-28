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

    func testBackoffTreatsNonPositiveAttemptAsFirst() {
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: 0), 1)
        XCTAssertEqual(ScooterReconnectPolicy.backoffDelay(attempt: -3), 1)
    }
}
