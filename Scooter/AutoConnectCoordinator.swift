import CoreBluetooth
import Foundation

enum AutoConnectPolicy {
    /// With no saved favorite or prior connection, adopt the first identifiable W3/FF60 scooter.
    /// Never auto-connect to an unrelated BLE device.
    static func shouldConnect(
        identifier: UUID,
        target: UUID?,
        autoConnectEnabled: Bool,
        isConnected: Bool,
        isConnecting: Bool,
        advertisesVoltix: Bool,
        likelyW3Max: Bool,
        debugAutoConnect: Bool
    ) -> Bool {
        guard !isConnected, !isConnecting else { return false }
        if debugAutoConnect { return advertisesVoltix || likelyW3Max }
        guard autoConnectEnabled else { return false }
        if let target { return identifier == target }
        return advertisesVoltix || likelyW3Max
    }
}

enum AutoConnectCoordinator {
    static func configure(controller: ScooterController) {
        let autoConnectAnyFF60 = ProcessInfo.processInfo.arguments.contains("-autoConnectFF60")
        controller.bluetoothBootstrap = { c in
            c.refreshSavedScooterFromStore()
            guard c.autoConnectEnabled else {
                c.startScan()
                return
            }
            let name = c.savedFavorite?.displayName ?? "your scooter"
            if let id = c.autoConnectID, let peripheral = c.retrievePeripheral(id: id) {
                c.status = "Looking for \(name)…"
                c.connect(peripheral)
                return
            }
            c.startScan()
        }

        controller.shouldAutoConnect = { id, _, name, advertisesVoltix in
            AutoConnectPolicy.shouldConnect(
                identifier: id,
                target: controller.autoConnectID,
                autoConnectEnabled: controller.autoConnectEnabled,
                isConnected: controller.isConnected,
                isConnecting: controller.isConnecting,
                advertisesVoltix: advertisesVoltix,
                likelyW3Max: ScooterIdentity.likelyW3Max(advertisedName: name),
                debugAutoConnect: autoConnectAnyFF60
            )
        }
    }
}
