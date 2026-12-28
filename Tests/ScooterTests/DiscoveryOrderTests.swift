import XCTest
@testable import Scooter

final class DiscoveryOrderTests: XCTestCase {
    private func insert(_ name: String, priority: Bool, into rows: inout [(name: String, priority: Bool)]) {
        let index = DiscoveryOrder.insertionIndex(
            isPriority: priority,
            existingPriorities: rows.map(\.priority)
        )
        rows.insert((name, priority), at: index)
    }

    func testFirstPriorityDeviceGoesFirst() {
        XCTAssertEqual(DiscoveryOrder.insertionIndex(isPriority: true, existingPriorities: []), 0)
    }

    func testNonPriorityDeviceAppends() {
        XCTAssertEqual(DiscoveryOrder.insertionIndex(isPriority: false, existingPriorities: [true, false]), 2)
    }

    func testNewScooterJoinsPriorityGroupInArrivalOrder() {
        XCTAssertEqual(DiscoveryOrder.insertionIndex(isPriority: true, existingPriorities: [true, true, false]), 2)
    }

    func testPriorityDeviceGoesAboveExistingNonScooters() {
        XCTAssertEqual(DiscoveryOrder.insertionIndex(isPriority: true, existingPriorities: [false, false]), 0)
    }

    func testNewDevicesNeverReshuffleExistingRows() {
        var rows: [(name: String, priority: Bool)] = []
        insert("phone", priority: false, into: &rows)
        insert("scooter", priority: true, into: &rows)
        insert("mac", priority: false, into: &rows)
        insert("speaker", priority: false, into: &rows)
        insert("scooter-two", priority: true, into: &rows)

        XCTAssertEqual(rows.map(\.name), ["scooter", "scooter-two", "phone", "mac", "speaker"])
    }
}
