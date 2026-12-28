import CoreBluetooth
import Foundation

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
            if autoConnectAnyFF60, !controller.isConnected, !controller.isConnecting {
                // Debug flag connects only to likely scooters, never arbitrary BLE devices.
                return advertisesVoltix || ScooterIdentity.likelyW3Max(advertisedName: name)
            }
            guard controller.autoConnectEnabled,
                  id == controller.autoConnectID,
                  !controller.isConnected,
                  !controller.isConnecting else { return false }
            return true
        }
    }
}
