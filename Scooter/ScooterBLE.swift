import Foundation
import CoreBluetooth
import Combine

// MARK: - Discovery

struct DiscoveredPeripheral: Identifiable {
    let id: UUID
    let peripheral: CBPeripheral
    var displayName: String
    var rssi: Int
    var advertisesVoltix: Bool
    var likelyW3Max: Bool
    var isSystemConnected: Bool = false
}


enum ScanFilter: String, CaseIterable {
    case voltixOnly = "Scooters only (FF60)"
    case allNamed = "All named devices"

    /// Applied in software because a CoreBluetooth service filter hides the W3 Max,
    /// which does not reliably include FF60 in its advertising packet.
    func includes(name: String, advertisesVoltix: Bool) -> Bool {
        switch self {
        case .allNamed: return !name.isEmpty
        case .voltixOnly: return advertisesVoltix || ScooterIdentity.likelyW3Max(advertisedName: name)
        }
    }
}

enum ScooterIdentity {
    static let exampleSerial = "US2603013795W3MAX"

    static func likelyW3Max(advertisedName: String) -> Bool {
        let upper = advertisedName.uppercased()
        if upper.contains("W3MAX") { return true }
        if upper.contains("VOLTIX") { return true }
        if upper.contains("13795") { return true }
        return false
    }
}

// MARK: - BLE controller

enum ScooterReconnectPolicy {
    /// Exponential backoff capped at 30 seconds. Attempt 1 waits 1 s.
    static func backoffDelay(attempt: Int) -> TimeInterval {
        let safeAttempt = max(1, attempt)
        return min(pow(2.0, Double(safeAttempt - 1)), 30.0)
    }

    /// A pending CoreBluetooth connect can survive process relaunch indefinitely.
    /// Stop waiting after this long so the app returns to a fresh scan.
    static let connectTimeout: TimeInterval = 15
}

final class ScooterController: NSObject, ObservableObject {
    @Published var bluetoothReady = false
    @Published var bluetoothError: String?
    @Published var isScanning = false
    @Published var discovered: [DiscoveredPeripheral] = []
    @Published var scanFilter: ScanFilter = .voltixOnly
    @Published var status = "Scanning off"
    @Published var isConnected = false
    /// True from `connect(_:)` until GATT setup finishes, fails, or disconnects.
    @Published var isConnecting = false
    @Published var telemetry = ScooterTelemetry()
    @Published var connectedID: UUID?
    @Published var log: [LogLine] = []
    @Published var runner: VariantRunner?
    @Published var winners: [String: String] = UserDefaults.standard.dictionary(forKey: "voltix.winners") as? [String: String] ?? [:]
    @Published var writeTypeNote = ""
    @Published var savedFavorite: SavedScooter? = SavedScooterStore.shared.loadFavorite()
    @Published var autoConnectEnabled: Bool = SavedScooterStore.shared.autoConnectEnabled

    /// Called when Bluetooth powers on; default behavior is `startScan()` when nil.
    var bluetoothBootstrap: ((ScooterController) -> Void)?
    /// Return true to connect immediately when this peripheral appears while scanning.
    /// Arguments: identifier, peripheral, display name, advertises FF60.
    var shouldAutoConnect: ((UUID, CBPeripheral, String, Bool) -> Bool)?

    private var rx: [UInt8] = []
    private var discoverySeen: [UUID: Int] = [:]
    private var pollsWithoutReply = 0
    private var pollFrame: Data = Voltix.queryCarFrame(sub: nil)
    private var lastMeterAt: Date?
    private var lastHeartbeatAt: Date?

    private var central: CBCentralManager?
    private var connected: CBPeripheral?
    /// Peripheral passed to `connect` before `didConnect` (for Cancel).
    private var connectingPeripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var notifyCharacteristic: CBCharacteristic?
    private var notifyEnabled = false
    private var pollTimer: Timer?
    private var setupTimer: Timer?
    private var connectTimer: Timer?

    /// True from an explicit connect until an explicit disconnect or a wrong-device failure.
    /// CoreBluetooth keeps a pending connect alive in the background and restores it on relaunch,
    /// which is what keeps the scooter linked when the screen locks.
    private var wantsConnection = false
    private var reconnectWorkItem: DispatchWorkItem?
    private var reconnectAttempt = 0
    private static let centralRestoreID = "com.duketopceo.scooter.central"

    override init() {
        super.init()
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionRestoreIdentifierKey: Self.centralRestoreID]
        )
    }

    func refreshSavedScooterFromStore() {
        savedFavorite = SavedScooterStore.shared.loadFavorite()
        autoConnectEnabled = SavedScooterStore.shared.autoConnectEnabled
    }

    func setAutoConnect(_ enabled: Bool) {
        autoConnectEnabled = enabled
        SavedScooterStore.shared.autoConnectEnabled = enabled
    }

    func saveFavoriteFromCurrentConnection() {
        guard let peripheral = connected else { return }
        var name = peripheral.name ?? ""
        if name.isEmpty, let sn = telemetry.serial, !sn.isEmpty { name = sn }
        if name.isEmpty { name = "My scooter" }
        let fav = SavedScooter(id: peripheral.identifier, displayName: name, savedAt: Date())
        SavedScooterStore.shared.saveFavorite(fav)
        savedFavorite = fav
        status = "Saved \(name) as your scooter"
    }

    func clearSavedFavorite() {
        SavedScooterStore.shared.clearFavorite()
        savedFavorite = nil
    }

    var isCurrentConnectionFavorite: Bool {
        guard let fav = savedFavorite, let id = connectedID else { return false }
        return fav.id == id
    }

    /// Saved scooter wins; otherwise reconnect to the last scooter that completed GATT setup.
    var autoConnectID: UUID? { savedFavorite?.id ?? SavedScooterStore.shared.lastConnectedID }

    func retrievePeripheral(id: UUID) -> CBPeripheral? {
        central?.retrievePeripherals(withIdentifiers: [id]).first
    }

    func setScanFilter(_ filter: ScanFilter) {
        guard filter != scanFilter else { return }
        scanFilter = filter
        if isScanning { startScan() }
    }

    func startScan() {
        guard let central, central.state == .poweredOn else {
            status = "Waiting for Bluetooth…"
            return
        }
        discovered.removeAll()
        discoverySeen.removeAll()
        isScanning = true
        BLEDiagnostics.log("SCAN start filter=\(scanFilter.rawValue) services=nil (software filter)")
        let mode = scanFilter == .voltixOnly ? "FF60 scooters" : "all named BLE"
        status = "Scanning for \(mode)…"
        // Scan unfiltered: the W3 Max does not reliably put FF60 in its advertising
        // packet, so a CoreBluetooth service filter can hide it. Filter results below.
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        adoptSystemConnectedPeripherals()
    }

    func stopScan() {
        central?.stopScan()
        isScanning = false
        BLEDiagnostics.log("SCAN stop discovered=\(discovered.count)")
        if discovered.isEmpty, scanFilter == .voltixOnly, !isConnected {
            status = "No FF60 devices found. Power the scooter on, stand within ~2 m, then Rescan—or switch to All named devices."
        } else if !isConnected {
            status = "Scan stopped"
        }
    }

    func connect(_ peripheral: CBPeripheral) {
        stopScan()
        cancelSetupTimer()
        cancelConnectTimeout()
        cancelReconnect()
        reconnectAttempt = 0
        wantsConnection = true
        pollTimer?.invalidate()
        pollTimer = nil
        // Drop any prior link before starting a new attempt.
        cancelTrackedConnections(except: peripheral)
        writeCharacteristic = nil
        notifyCharacteristic = nil
        notifyEnabled = false
        isConnected = false
        connected = nil
        connectedID = nil
        isConnecting = true
        connectingPeripheral = peripheral
        bluetoothError = nil
        status = "Connecting to \(peripheral.name ?? "device")…"
        BLEDiagnostics.log("CONNECT start id=\(peripheral.identifier.uuidString) name=\(peripheral.name ?? "nil") state=\(peripheral.state.rawValue)")
        if peripheral.state == .connected {
            cancelReconnect()
            reconnectAttempt = 0
            attach(peripheral, statusText: "Connected. Discovering services…")
        } else {
            central?.connect(peripheral, options: nil)
            beginConnectTimeout(for: peripheral)
        }
    }

    func disconnect() {
        wantsConnection = false
        cancelReconnect()
        cancelSetupTimer()
        cancelConnectTimeout()
        pollTimer?.invalidate()
        pollTimer = nil
        cancelTrackedConnections(except: nil)
        resetSessionState()
        status = "Disconnected"
    }

    /// Cancels CoreBluetooth links for tracked peripherals. Skips `except` to avoid
    /// cancel+reconnect races when switching to the same peripheral.
    private func cancelTrackedConnections(except: CBPeripheral?) {
        var seen = Set<UUID>()
        for candidate in [connected, connectingPeripheral] {
            guard let peripheral = candidate else { continue }
            if let except, peripheral === except { continue }
            guard seen.insert(peripheral.identifier).inserted else { continue }
            central?.cancelPeripheralConnection(peripheral)
        }
    }

    private func cancelReconnect() {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
    }

    /// Called after an unexpected drop: hand CoreBluetooth a pending connect so the system
    /// reconnects even while the app is backgrounded or the screen is locked.
    private func beginReconnect(to peripheral: CBPeripheral) {
        guard wantsConnection else { return }
        connectingPeripheral = peripheral
        isConnecting = true
        isConnected = false
        peripheral.delegate = self
        bluetoothError = nil
        status = "Connection lost. Reconnecting…"
        central?.connect(peripheral, options: nil)
        beginConnectTimeout(for: peripheral)
    }

    /// Pending connects normally complete on their own. Retry after a failed attempt with backoff.
    private func scheduleReconnect(to peripheral: CBPeripheral) {
        guard wantsConnection else { return }
        cancelReconnect()
        reconnectAttempt += 1
        let delay = ScooterReconnectPolicy.backoffDelay(attempt: reconnectAttempt)
        connectingPeripheral = peripheral
        isConnecting = true
        isConnected = false
        status = "Reconnecting to scooter…"
        let work = DispatchWorkItem { [weak self, weak peripheral] in
            guard let self, let peripheral, self.wantsConnection else { return }
            self.connectingPeripheral = peripheral
            self.isConnecting = true
            peripheral.delegate = self
            self.central?.connect(peripheral, options: nil)
            self.beginConnectTimeout(for: peripheral)
        }
        reconnectWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func resetSessionState() {
        connected = nil
        connectingPeripheral = nil
        writeCharacteristic = nil
        notifyCharacteristic = nil
        notifyEnabled = false
        isConnected = false
        isConnecting = false
        connectedID = nil
        telemetry = ScooterTelemetry()
        rx.removeAll()
        runner = nil
        lastMeterAt = nil
        lastHeartbeatAt = nil
    }

    private func cancelSetupTimer() {
        setupTimer?.invalidate()
        setupTimer = nil
    }

    private func cancelConnectTimeout() {
        connectTimer?.invalidate()
        connectTimer = nil
    }

    private func beginConnectTimeout(for peripheral: CBPeripheral) {
        cancelConnectTimeout()
        connectTimer = Timer.scheduledTimer(withTimeInterval: ScooterReconnectPolicy.connectTimeout, repeats: false) { [weak self, weak peripheral] _ in
            guard let self, let peripheral, peripheral === self.connectingPeripheral,
                  self.wantsConnection, !self.isConnected else { return }
            BLEDiagnostics.log("CONNECT timeout id=\(peripheral.identifier.uuidString) name=\(peripheral.name ?? "nil") state=\(peripheral.state.rawValue)")
            self.wantsConnection = false
            self.cancelReconnect()
            self.cancelSetupTimer()
            self.central?.cancelPeripheralConnection(peripheral)
            self.resetSessionState()
            self.status = "Scooter did not respond. Scanning again…"
            self.startScan()
        }
    }

    private func beginSetupTimeout(for peripheral: CBPeripheral) {
        cancelSetupTimer()
        setupTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self, weak peripheral] _ in
            guard let self, let peripheral, peripheral === self.connected else { return }
            self.failSetup("Setup timed out (no FF60 GATT). Wrong device or scooter asleep—Disconnect and try another row.")
        }
    }

    /// Writes one frame to FF62 and logs it. `withResponse` nil = what the characteristic offers (no-response first).
    @discardableResult
    func send(_ data: Data, note: String = "", withResponse: Bool? = nil) -> Bool {
        let bytes = [UInt8](data)
        if bytes.count > 2, Voltix.forbidden.contains(bytes[2]) {
            addLog(.info, "REFUSED \(Voltix.hex(bytes)): bind/reset/OTA commands are blocked")
            return false
        }
        guard let connected, let writeCharacteristic else {
            addLog(.info, "Not connected: \(note)")
            return false
        }
        let props = writeCharacteristic.properties
        let type: CBCharacteristicWriteType
        if let withResponse {
            type = withResponse ? .withResponse : .withoutResponse
        } else {
            type = props.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        }
        connected.writeValue(data, for: writeCharacteristic, type: type)
        addLog(.tx, "\(Voltix.hex(bytes))\(note.isEmpty ? "" : "  \(note)")\(type == .withResponse ? "  [w/resp]" : "")")
        return true
    }

    func sendRaw(_ hex: String, addFraming: Bool, withResponse: Bool?) {
        guard let bytes = Voltix.parseHex(hex) else { addLog(.info, "Bad hex: \(hex)"); return }
        if addFraming {
            guard bytes.count >= 2 else { addLog(.info, "Need at least CMD and PARAM"); return }
            send(Voltix.frame(bytes[0], param: bytes[1], payload: Array(bytes.dropFirst(2))), note: "raw", withResponse: withResponse)
        } else {
            send(Data(bytes), note: "raw", withResponse: withResponse)
        }
    }

    func addLog(_ dir: LogLine.Dir, _ text: String) {
        BLEDiagnostics.log("LOG \(dir.rawValue) \(text)")
        log.append(LogLine(time: Date(), dir: dir, text: text))
        if log.count > 800 { log.removeFirst(log.count - 800) }
    }

    var logText: String { log.map(\.line).joined(separator: "\n") }

    // MARK: Commands (confirmed: gear. Everything else experimental until a winner is saved.)

    func lock()                    { send(Voltix.lockFrame(), note: "lock") }
    func unlock(pwd: String?)      { send(Voltix.unlockFrame(password: pwd), note: "unlock") }
    func setGear(_ g: Int)         { send(Voltix.gearFrame(g), note: "gear \(g)") }

    func setLight(_ on: Bool) {
        if let saved = winnerFrame("light") {
            send(on ? saved : Self.zeroed(saved), note: "light \(on ? "on" : "off") (saved winner)")
        } else {
            send(Voltix.frame(0x33, param: 2, payload: [on ? 1 : 0]), note: "light \(on ? "on" : "off") [v1]")
            send(Voltix.frame(0x33, param: 2, payload: [on ? 1 : 0, on ? 1 : 0]), note: "light \(on ? "on" : "off") [v2]")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.send(Voltix.query(.queryLight), note: "query lights") }
    }

    func setSpeedLimit(_ kmh: Int) {
        if let saved = winnerFrame("speed") {
            var p = Voltix.payload([UInt8](saved)); if !p.isEmpty { p[0] = UInt8(clamping: kmh) }
            let b = [UInt8](saved)
            send(Voltix.frame(b[2], param: b[3], payload: p), note: "speed limit \(kmh) (saved shape)")
        } else {
            send(Voltix.frame(0x36, param: 2, payload: [UInt8(clamping: kmh)]), note: "speed limit \(kmh) km/h")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.send(Voltix.query(.querySpeedLimit), note: "query speed limit") }
    }

    func setCruise(_ on: Bool) {
        if let saved = winnerFrame("cruise") {
            send(on ? saved : Self.zeroed(saved), note: "cruise \(on ? "on" : "off") (saved winner)")
        } else {
            send(Voltix.frame(0x38, param: 2, payload: [on ? 1 : 0]), note: "cruise \(on ? "on" : "off")")
        }
    }

    func setStartMode(zeroStart: Bool) { send(Voltix.frame(0x39, param: 2, payload: [zeroStart ? 1 : 0, 0]), note: "start mode \(zeroStart ? "zero-start" : "kick")") }
    func setUnits(miles: Bool) { send(Voltix.frame(0x3C, param: 2, payload: [miles ? 1 : 0]), note: "units \(miles ? "mi" : "km")") }
    func setEBrake(_ level: Int) { send(Voltix.frame(0x37, param: 2, payload: [UInt8(clamping: level)]), note: "e-brake \(level)") }
    func setGaugeBrightness(_ level: Int) { send(Voltix.frame(0x34, param: 2, payload: [UInt8(clamping: level)]), note: "brightness \(level)") }
    func setDriveMode(_ mode: Int) { send(Voltix.frame(0x3B, param: 2, payload: [UInt8(clamping: mode)]), note: "drive mode \(mode)") }
    func setSmartLock(_ on: Bool) { send(Voltix.frame(0x47, param: 2, payload: [on ? 1 : 0]), note: "smart lock \(on)") }

    func queryAll() {
        let qs: [(Voltix.Cmd, UInt8?, String)] = [(.querySN, nil, "serial"), (.querySpeedLimit, nil, "speed limit"), (.queryLight, nil, "lights"),
                                                  (.queryBMSVoltage, 0, "BMS voltage"), (.queryBMSInfo, 0, "BMS info"), (.queryFirmware, 0, "firmware")]
        for (i, q) in qs.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.3) { [weak self] in self?.send(Voltix.query(q.0, sub: q.1), note: "query \(q.2)") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in self?.send(Voltix.frame(0x3E, param: 1), note: "query trip (0x3E)") }
    }

    // MARK: Variant runner

    func startVariants(_ kind: VariantRunner.Kind, value: Int = 0) {
        let list: [Candidate]
        switch kind {
        case .light: list = Candidate.lightOn()
        case .speed: list = Candidate.speedLimit(value)
        case .cruise: list = Candidate.cruiseOn(gear: value)
        case .poll: list = Candidate.queryCar()
        }
        runner = VariantRunner(kind: kind, candidates: list, index: 0)
        addLog(.info, "--- \(kind.title) variants: \(list.count) to try ---")
        sendCurrentVariant()
    }

    func sendCurrentVariant() {
        guard let r = runner, r.index < r.candidates.count else { return }
        let c = r.candidates[r.index]
        if r.kind == .poll { pollFrame = c.frame; pollsWithoutReply = 0 }
        send(c.frame, note: "\(r.kind.title) #\(r.index + 1): \(c.label)", withResponse: c.withResponse)
    }

    func nextVariant() {
        guard var r = runner else { return }
        if r.kind == .light, r.index < r.candidates.count {
            send(Self.zeroed(r.candidates[r.index].frame), note: "undo #\(r.index + 1)", withResponse: r.candidates[r.index].withResponse)
        }
        r.index += 1
        runner = r
        if r.index >= r.candidates.count {
            addLog(.info, "--- \(r.kind.title): no more variants. Copy the log and send it over. ---")
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.sendCurrentVariant() }
        }
    }

    func markWorked() {
        guard let r = runner, r.index < r.candidates.count else { return }
        let c = r.candidates[r.index]
        winners[r.kind.rawValue] = Voltix.hex(c.frame)
        winners[r.kind.rawValue + ".label"] = c.label
        UserDefaults.standard.set(winners, forKey: "voltix.winners")
        addLog(.info, "*** WORKED: \(r.kind.title) #\(r.index + 1) \(c.label) = \(Voltix.hex(c.frame)) (saved) ***")
        runner = nil
    }

    func clearWinner(_ kind: VariantRunner.Kind) {
        winners[kind.rawValue] = nil; winners[kind.rawValue + ".label"] = nil
        UserDefaults.standard.set(winners, forKey: "voltix.winners")
        if kind == .poll { pollFrame = Voltix.queryCarFrame(sub: nil) }
    }

    private func winnerFrame(_ key: String) -> Data? { winners[key].flatMap(Voltix.parseHex).map { Data($0) } }

    static func zeroed(_ frame: Data) -> Data {
        let b = [UInt8](frame)
        guard b.count >= 9 else { return frame }
        let p = Voltix.payload(b).map { _ in UInt8(0) }
        let crc = Voltix.crc16Modbus(Array(b[2..<(b.count - 4)]))
        let bigEndian = b[b.count - 4] == UInt8(crc >> 8) && b[b.count - 3] == UInt8(crc & 0xFF) && (crc >> 8) != (crc & 0xFF)
        return Voltix.frame(b[2], param: b[3], payload: p, crcBigEndian: bigEndian)
    }

    private func upsertDiscovery(
        peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi: Int
    ) {
        let advertisesVoltix = Voltix.advertisesVoltix(in: advertisementData)
        let advName = peripheral.name
            ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
        guard scanFilter.includes(name: advName ?? "", advertisesVoltix: advertisesVoltix) else { return }

        let displayName: String
        if let advName, !advName.isEmpty {
            displayName = advName
        } else if advertisesVoltix {
            displayName = "Scooter (no name, FF60)"
        } else {
            displayName = "Unnamed device"
        }

        let entry = DiscoveredPeripheral(
            id: peripheral.identifier,
            peripheral: peripheral,
            displayName: displayName,
            rssi: rssi,
            advertisesVoltix: advertisesVoltix,
            likelyW3Max: ScooterIdentity.likelyW3Max(advertisedName: displayName)
        )

        if let idx = discovered.firstIndex(where: { $0.id == peripheral.identifier }) {
            // RSSI changes constantly; replace in place so rows never reorder.
            discovered[idx] = entry
        } else {
            let priorities = discovered.map { $0.likelyW3Max || $0.advertisesVoltix }
            let index = DiscoveryOrder.insertionIndex(
                isPriority: entry.likelyW3Max || entry.advertisesVoltix,
                existingPriorities: priorities
            )
            discovered.insert(entry, at: index)
        }

        let seen = (discoverySeen[peripheral.identifier] ?? 0) + 1
        discoverySeen[peripheral.identifier] = seen
        if seen == 1 || seen % 10 == 0 {
            let advServices = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []).map(\.uuidString).joined(separator: ",")
            let overflow = (advertisementData[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID] ?? []).map(\.uuidString).joined(separator: ",")
            let mfg = (advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data).map { Voltix.hex($0) } ?? "nil"
            let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? "nil"
            let tx = advertisementData[CBAdvertisementDataTxPowerLevelKey].map { "\($0)" } ?? "nil"
            let connectable = advertisementData[CBAdvertisementDataIsConnectable].map { "\($0)" } ?? "nil"
            BLEDiagnostics.log("ADV #\(seen) id=\(peripheral.identifier.uuidString) name=\(displayName) localName=\(localName) rssi=\(rssi) voltix=\(advertisesVoltix) likelyW3=\(entry.likelyW3Max) connectable=\(connectable) tx=\(tx) services=[\(advServices)] overflow=[\(overflow)] mfg=\(mfg)")
        }
        if shouldAutoConnect?(peripheral.identifier, peripheral, displayName, advertisesVoltix) == true {
            BLEDiagnostics.log("AUTOCONNECT id=\(peripheral.identifier.uuidString) name=\(displayName)")
            connect(peripheral)
        }
    }

    /// A scooter already linked to this iPad stops advertising, so a normal scan
    /// cannot see it. List it and connect on tap, or auto-connect when it matches
    /// the saved scooter or the debug flag.
    private func adoptSystemConnectedPeripherals() {
        guard !isConnected, !isConnecting, let central else { return }
        let attached = central.retrieveConnectedPeripherals(withServices: [Voltix.service])
        for peripheral in attached {
            let name = peripheral.name.flatMap { $0.isEmpty ? nil : $0 } ?? "Scooter (FF60)"
            BLEDiagnostics.log("SYSTEMCONNECTED id=\(peripheral.identifier.uuidString) name=\(name)")

            let entry = DiscoveredPeripheral(
                id: peripheral.identifier,
                peripheral: peripheral,
                displayName: name,
                rssi: 0,
                advertisesVoltix: true,
                likelyW3Max: ScooterIdentity.likelyW3Max(advertisedName: name),
                isSystemConnected: true
            )
            if let idx = discovered.firstIndex(where: { $0.id == peripheral.identifier }) {
                discovered[idx] = entry
            } else {
                let priorities = discovered.map { $0.likelyW3Max || $0.advertisesVoltix }
                let index = DiscoveryOrder.insertionIndex(isPriority: true, existingPriorities: priorities)
                discovered.insert(entry, at: index)
            }

            if shouldAutoConnect?(peripheral.identifier, peripheral, name, true) == true {
                BLEDiagnostics.log("AUTOCONNECT system id=\(peripheral.identifier.uuidString) name=\(name)")
                connect(peripheral)
                return
            }
        }
    }

    private func voltixService(on peripheral: CBPeripheral) -> CBService? {
        peripheral.services?.first(where: { Voltix.isService($0.uuid) })
    }

    private func cachedGATT(for peripheral: CBPeripheral) -> (notify: CBCharacteristic, write: CBCharacteristic)? {
        guard let service = voltixService(on: peripheral),
              let chars = service.characteristics,
              let notify = chars.first(where: { Voltix.isNotify($0.uuid) }),
              let write = chars.first(where: { Voltix.isWrite($0.uuid) }) else { return nil }
        return (notify, write)
    }

    private func tryFinishGATTSetup() {
        guard notifyEnabled, let writeChar = writeCharacteristic else { return }
        cancelSetupTimer()
        bluetoothError = nil
        connectingPeripheral = nil
        isConnecting = false
        isConnected = true
        status = "Connected to scooter"
        if let id = connectedID { SavedScooterStore.shared.lastConnectedID = id }
        BLEDiagnostics.log("GATT ready write=\(writeChar.uuid.uuidString) notify=\(notifyCharacteristic?.uuid.uuidString ?? "nil")")
        if let c = writeCharacteristic {
            var props: [String] = []
            if c.properties.contains(.write) { props.append("write") }
            if c.properties.contains(.writeWithoutResponse) { props.append("writeWithoutResponse") }
            writeTypeNote = props.joined(separator: ", ")
            addLog(.info, "Connected. FF62 supports: \(writeTypeNote). MTU (no response): \(connected?.maximumWriteValueLength(for: .withoutResponse) ?? 0)")
        }
        if let w = winnerFrame("poll") { pollFrame = w }
        send(Voltix.connectFrame(), note: "connect")
        BLEDiagnostics.log("SETUP sequence pollFrame=\(Voltix.hex(pollFrame))")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.send(Voltix.connectFrame(), note: "connect")
            self?.send(Voltix.heartbeatFrame(), note: "heartbeat")
            self?.lastHeartbeatAt = Date()
            self?.queryAll()
        }
        startPolling()
    }

    private func failSetup(_ message: String, disconnect: Bool = true) {
        BLEDiagnostics.log("FAIL \(message) disconnect=\(disconnect)")
        cancelSetupTimer()
        bluetoothError = message
        status = message
        if disconnect {
            wantsConnection = false
            cancelReconnect()
            let target = connected ?? connectingPeripheral
            resetSessionState()
            if let target {
                central?.cancelPeripheralConnection(target)
            }
        } else {
            isConnected = false
            isConnecting = false
        }
    }
}

extension ScooterController: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            bluetoothReady = true
            bluetoothError = nil
            BLEDiagnostics.log("BT poweredOn wantsConnection=\(wantsConnection) connecting=\(isConnecting) connected=\(isConnected) favorite=\(savedFavorite?.id.uuidString ?? "nil") auto=\(autoConnectEnabled)")
            if wantsConnection {
                if let pending = connectingPeripheral {
                    switch pending.state {
                    case .connected:
                        cancelReconnect()
                        reconnectAttempt = 0
                        attach(pending, statusText: "Reconnected to scooter")
                    case .connecting:
                        beginConnectTimeout(for: pending)
                    default:
                        central.connect(pending, options: nil)
                    }
                    return
                }
                if let active = connected {
                    if active.state == .connected {
                        if isConnecting, notifyEnabled, writeCharacteristic != nil {
                            tryFinishGATTSetup()
                        } else if let notify = notifyCharacteristic, writeCharacteristic != nil {
                            active.setNotifyValue(true, for: notify)
                        } else if writeCharacteristic == nil, !isConnecting {
                            attach(active, statusText: "Reconnected to scooter")
                        }
                    } else if active.state != .connecting {
                        isConnecting = true
                        isConnected = false
                        status = "Reconnecting to scooter…"
                        central.connect(active, options: nil)
                    }
                    return
                }
            }
            if let bootstrap = bluetoothBootstrap {
                bootstrap(self)
            } else {
                startScan()
            }
        case .poweredOff:
            bluetoothReady = false
            bluetoothError = "Bluetooth is off. Turn it on in Settings."
        case .unauthorized:
            bluetoothReady = false
            bluetoothError = "Bluetooth permission denied. Allow it in Settings."
        case .unsupported:
            bluetoothReady = false
            bluetoothError = "This device does not support Bluetooth LE."
        default:
            bluetoothReady = false
            bluetoothError = "Bluetooth unavailable."
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        upsertDiscovery(peripheral: peripheral, advertisementData: advertisementData, rssi: RSSI.intValue)
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
              !restored.isEmpty else { return }
        let savedID = savedFavorite?.id ?? connectedID ?? SavedScooterStore.shared.lastConnectedID
        let peripheral = restored.first(where: { $0.identifier == savedID }) ?? restored[0]
        peripheral.delegate = self
        wantsConnection = true
        connectedID = peripheral.identifier
        if peripheral.state == .connected {
            cancelReconnect()
            reconnectAttempt = 0
            // CoreBluetooth usually restores the cached FF60 service and characteristics.
            // Reuse them; calling discoverServices(nil) here stalled before any delegate callback.
            if let gatt = cachedGATT(for: peripheral) {
                connected = peripheral
                connectingPeripheral = nil
                writeCharacteristic = gatt.write
                notifyCharacteristic = gatt.notify
                notifyEnabled = gatt.notify.isNotifying
                isConnected = false
                isConnecting = true
                status = "Reconnected to scooter"
                beginSetupTimeout(for: peripheral)
                BLEDiagnostics.log("RESTORE cached GATT notify=\(gatt.notify.isNotifying) write=\(gatt.write.uuid.uuidString)")
            } else if let service = voltixService(on: peripheral) {
                connected = peripheral
                connectingPeripheral = nil
                isConnected = false
                isConnecting = true
                status = "Reconnected to scooter"
                beginSetupTimeout(for: peripheral)
                BLEDiagnostics.log("RESTORE cached service; discovering characteristics")
                peripheral.discoverCharacteristics([Voltix.notifyChar, Voltix.writeChar], for: service)
            } else {
                attach(peripheral, statusText: "Reconnected to scooter")
            }
        } else {
            connectingPeripheral = peripheral
            isConnecting = true
            isConnected = false
            status = "Reconnecting to scooter…"
            if peripheral.state != .connecting {
                central.connect(peripheral, options: nil)
            }
            beginConnectTimeout(for: peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        BLEDiagnostics.log("CONNECT didConnect id=\(peripheral.identifier.uuidString) name=\(peripheral.name ?? "nil") wants=\(wantsConnection)")
        guard wantsConnection, let pending = connectingPeripheral, pending === peripheral else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        cancelReconnect()
        reconnectAttempt = 0
        attach(peripheral, statusText: "Connected. Discovering services…")
    }

    private func attach(_ peripheral: CBPeripheral, statusText: String) {
        cancelConnectTimeout()
        BLEDiagnostics.log("ATTACH id=\(peripheral.identifier.uuidString) name=\(peripheral.name ?? "nil") status=\(statusText)")
        connected = peripheral
        connectingPeripheral = nil
        connectedID = peripheral.identifier
        peripheral.delegate = self
        bluetoothError = nil
        isConnected = false
        isConnecting = true
        status = statusText
        beginSetupTimeout(for: peripheral)
        peripheral.discoverServices([Voltix.service])
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        BLEDiagnostics.log("CONNECT fail id=\(peripheral.identifier.uuidString) error=\(error?.localizedDescription ?? "nil")")
        guard peripheral === connectingPeripheral, wantsConnection else { return }
        cancelSetupTimer()
        cancelConnectTimeout()
        resetSessionState()
        scheduleReconnect(to: peripheral)
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        BLEDiagnostics.log("DISCONNECT id=\(peripheral.identifier.uuidString) error=\(error?.localizedDescription ?? "nil")")
        guard peripheral === connected || peripheral === connectingPeripheral else { return }
        cancelSetupTimer()
        cancelConnectTimeout()
        pollTimer?.invalidate()
        pollTimer = nil
        resetSessionState()
        guard wantsConnection else {
            status = error == nil ? "Disconnected" : "Disconnected: \(error!.localizedDescription)"
            return
        }
        beginReconnect(to: peripheral)
    }
}

extension ScooterController: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === connected else { return }
        if let error {
            failSetup("Service discovery failed: \(error.localizedDescription)")
            return
        }
        BLEDiagnostics.log("SERVICES error=\(error?.localizedDescription ?? "nil") uuids=[\((peripheral.services ?? []).map(\.uuid.uuidString).joined(separator: ","))]")
        guard let services = peripheral.services, !services.isEmpty else {
            failSetup("No GATT services on this device—not a Voltix scooter.")
            return
        }
        guard let service = voltixService(on: peripheral) else {
            let listed = services.map { $0.uuid.uuidString }.joined(separator: ", ")
            failSetup("No FF60 service (found: \(listed)). Try another device in the list.")
            return
        }
        status = "Found FF60. Discovering characteristics…"
        peripheral.discoverCharacteristics([Voltix.notifyChar, Voltix.writeChar], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        guard peripheral === connected else { return }
        if let error {
            failSetup("Characteristic discovery failed: \(error.localizedDescription)")
            return
        }
        guard Voltix.isService(service.uuid) else { return }
        guard let characteristics = service.characteristics, !characteristics.isEmpty else {
            failSetup("FF60 service has no characteristics.")
            return
        }

        BLEDiagnostics.log("CHARS " + characteristics.map { "\($0.uuid.uuidString)[props=\($0.properties.rawValue),notify=\($0.isNotifying),value=\($0.value.map { Voltix.hex($0) } ?? "nil")]" }.joined(separator: " | "))
        for c in characteristics {
            if Voltix.isNotify(c.uuid) {
                notifyCharacteristic = c
                peripheral.setNotifyValue(true, for: c)
            } else if Voltix.isWrite(c.uuid) {
                writeCharacteristic = c
            }
        }

        if writeCharacteristic == nil {
            failSetup("Missing FF62 write characteristic on FF60 service.")
            return
        }
        if notifyCharacteristic == nil {
            failSetup("Missing FF61 notify characteristic on FF60 service.")
            return
        }
        if notifyEnabled {
            tryFinishGATTSetup()
        } else {
            status = "Enabling notifications…"
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard peripheral === connected else { return }
        if let error {
            failSetup("Notify setup failed: \(error.localizedDescription)")
            return
        }
        guard Voltix.isNotify(characteristic.uuid) else { return }
        notifyEnabled = characteristic.isNotifying
        BLEDiagnostics.log("NOTIFY state isNotifying=\(characteristic.isNotifying) error=\(error?.localizedDescription ?? "nil")")
        if notifyEnabled {
            tryFinishGATTSetup()
        } else {
            failSetup("Notifications disabled on FF61.")
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === connected else { return }
        if let error { addLog(.info, "Write error: \(error.localizedDescription)") }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard peripheral === connected, error == nil, Voltix.isNotify(characteristic.uuid), let data = characteristic.value else {
            if let error { BLEDiagnostics.log("RX error=\(error.localizedDescription)") }
            return
        }
        BLEDiagnostics.log("RX raw len=\(data.count) \(Voltix.hex(data))")
        rx += [UInt8](data)
        let frames = Voltix.extractFrames(&rx)
        if frames.isEmpty { addLog(.rx, "\(Voltix.hex(data))  (partial)") }
        for f in frames { handle(f) }
    }

    private func handle(_ f: [UInt8]) {
        let p = Voltix.payload(f)
        let cmd = f[2]
        BLEDiagnostics.log("FRAME len=\(f.count) cmd=0x\(String(format: "%02X", cmd)) param=\(f.count > 3 ? f[3] : 0) payload=[\(Voltix.hex(p))] crcOK=\(Voltix.crcOK(f))")
        let name = Voltix.Cmd(rawValue: cmd).map { "\($0)" } ?? String(format: "0x%02X", cmd)
        let isMeter1 = cmd == Voltix.Cmd.meter1.rawValue
        let isMeter2 = cmd == Voltix.Cmd.meter2.rawValue
        let crc = (Voltix.crcOK(f) || isMeter1 || isMeter2) ? "" : "  CRC?"
        let changed = isMeter1 ? p != telemetry.rawQueryCar : (isMeter2 ? p != telemetry.rawMeter2 : true)
        if !isMeter1 && !isMeter2 || changed {
            addLog(.rx, "\(Voltix.hex(f))  \(name)\(crc)")
        }
        // W3 Max param 0x05 replies are acknowledgements. Their payload is empty or a
        // status byte; never let one overwrite fields decoded from telemetry pushes.
        if f.count > 3, f[3] == 5 { return }
        switch cmd {
        case Voltix.Cmd.meter1.rawValue:
            pollsWithoutReply = 0
            lastMeterAt = Date()
            if p.count >= 5 { var t = telemetry; Voltix.applyQueryCar(p, to: &t); telemetry = t }
        case Voltix.Cmd.meter2.rawValue:
            lastMeterAt = Date()
            var t = telemetry
            Voltix.applyMeter2(p, to: &t, tempOffset: 14, tempScale: 1.0)
            t.lastUpdate = Date()
            telemetry = t
        case Voltix.Cmd.queryCar.rawValue:
            pollsWithoutReply = 0
            lastMeterAt = Date()
            if f[3] == 2 || p.count >= 14 { var t = telemetry; Voltix.applyMeter2(p, to: &t); telemetry = t }
            if p.count >= 5 { var t = telemetry; Voltix.applyQueryCar(p, to: &t); telemetry = t }
        case Voltix.Cmd.querySpeedLimit.rawValue:
            // The W3 Max answers 0x62 with two bytes (0A 1E), not the one-byte limit
            // used by the generic parser. Only accept an unambiguous single byte.
            if p.count == 1, let v = p.first, v > 0, v < 80 { telemetry.speedLimitKmh = Int(v) }
        case Voltix.Cmd.queryLight.rawValue, Voltix.Cmd.light.rawValue:
            if let v = p.first { telemetry.lightFlags = v }
        case Voltix.Cmd.querySN.rawValue:
            let serial = String(bytes: p.filter { $0 >= 0x20 && $0 < 0x7F }, encoding: .ascii) ?? ""
            if !serial.isEmpty { telemetry.serial = serial }
        case Voltix.Cmd.queryFirmware.rawValue:
            if !p.isEmpty { telemetry.firmware = Voltix.hex(p) }
        case Voltix.Cmd.queryBMSVoltage.rawValue, Voltix.Cmd.queryBMSInfo.rawValue:
            if p.count >= 6 { var t = telemetry; Voltix.applyMeter2(p, to: &t); telemetry = t }
        case Voltix.Cmd.singleMile.rawValue:
            if !p.isEmpty { telemetry.tripRaw = p }
        default:
            break
        }
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            // The W3 Max pushes 0x20/0x21 about three times a second. Do not poll on top of it.
            if let last = self.lastMeterAt, Date().timeIntervalSince(last) < 2.5 {
                if Date().timeIntervalSince(self.lastHeartbeatAt ?? .distantPast) >= 10 {
                    self.send(Voltix.heartbeatFrame(), note: "heartbeat")
                    self.lastHeartbeatAt = Date()
                }
                return
            }
            BLEDiagnostics.log("POLL send frame=\(Voltix.hex(self.pollFrame)) unansweredBefore=\(self.pollsWithoutReply)")
            self.send(self.pollFrame, note: "")
            self.pollsWithoutReply += 1
            if self.pollsWithoutReply == 4, self.winners["poll"] == nil, self.runner?.kind != .poll {
                self.pollFrame = self.pollFrame.count == 9 ? Voltix.queryCarFrame(sub: 0x01) : Voltix.queryCarFrame(sub: nil)
                self.addLog(.info, "No telemetry yet: switching poll to \(Voltix.hex(self.pollFrame))")
                self.pollsWithoutReply = 0
            }
        }
    }
}

struct LogLine: Identifiable {
    enum Dir: String { case tx = "→", rx = "←", info = "•" }
    let id = UUID()
    let time: Date
    let dir: Dir
    let text: String
    var line: String {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"
        return "\(f.string(from: time)) \(dir.rawValue) \(text)"
    }
}

struct VariantRunner {
    enum Kind: String { case light, speed, cruise, poll
        var title: String {
            switch self {
            case .light: "Light"
            case .speed: "Speed limit"
            case .cruise: "Cruise"
            case .poll: "Telemetry poll"
            }
        }
    }
    let kind: Kind
    let candidates: [Candidate]
    var index: Int
    var current: Candidate? { index < candidates.count ? candidates[index] : nil }
}
