import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: ScooterController
    @EnvironmentObject private var tripRecorder: TripRecorder
    @State private var gear = 1
    @State private var speedLimitKmh = 25
    @State private var cruiseOn = false
    @State private var lightOn = false
    @State private var unlockCode = ""
    @State private var showDebug = false
    @State private var titleTaps = 0
    @State private var zeroStart = false
    @State private var miles = false
    @State private var eBrake = 1
    @State private var brightness = 3

    var body: some View {
        NavigationStack {
            Form {
                statusSection
                scanFilterSection
                if let fav = controller.savedFavorite, !controller.isConnected {
                    Section("Saved scooter") {
                        Text("Will auto-connect to \(fav.displayName) when it appears.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
                if !controller.discovered.isEmpty {
                    discoveredSection
                }
                if controller.isConnected {
                    myScooterSection
                    rideSection
                    dashboardSection
                    controlsSection
                } else {
                    identifyHelpSection
                }
            }
            .navigationTitle("W3 Max")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("W3 Max").font(.headline)
                        .onTapGesture {
                            titleTaps += 1
                            if titleTaps >= 5 { titleTaps = 0; showDebug = true }
                        }
                }
            }
            .sheet(isPresented: $showDebug) { DebugView(controller: controller) }
        }
    }

    private var myScooterSection: some View {
        Section("My scooter") {
            if controller.isCurrentConnectionFavorite {
                Label("Saved as your scooter", systemImage: "star.fill")
                    .foregroundColor(.yellow)
            } else {
                Button("Save as my scooter") {
                    controller.saveFavoriteFromCurrentConnection()
                }
            }
        }
    }

    private var rideSection: some View {
        Section("Trip log") {
            if tripRecorder.isRecording {
                Label("Recording ride…", systemImage: "record.circle")
                    .foregroundColor(.red)
                Button("End ride", role: .destructive) {
                    tripRecorder.endRide()
                }
            } else {
                Button("Start ride") {
                    tripRecorder.startRide()
                }
            }
            if let err = tripRecorder.locationError {
                Text(err).font(.footnote).foregroundColor(.red)
            }
            Text("GPS route and scooter speed are saved on this device. View past rides on the Trips tab.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }

    private var statusSection: some View {
        Section("Bluetooth") {
            Text(controller.status)
            if let message = controller.bluetoothError {
                Text(message).foregroundColor(.red)
            }
            HStack {
                Button(controller.isScanning ? "Stop scan" : "Rescan",
                       action: controller.isScanning ? controller.stopScan : controller.startScan)
                if controller.isConnected {
                    Spacer()
                    Button("Disconnect", role: .destructive, action: controller.disconnect)
                }
            }
        }
    }

    private var scanFilterSection: some View {
        Section("Scan filter") {
            Picker("Show", selection: Binding(
                get: { controller.scanFilter },
                set: { controller.setScanFilter($0) }
            )) {
                ForEach(ScanFilter.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            Text("HopCycle/W3 Max uses the Voltix FF60 protocol (same as the official Voltix app QR on the stem). Filter by FF60, not by app name “Scooter”.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }

    private var discoveredSection: some View {
        Section("Found devices (strongest signal first)") {
            ForEach(controller.discovered) { item in
                Button {
                    controller.connect(item.peripheral)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                            Text(item.displayName)
                                .lineLimit(1)
                            Label("\(item.rssi) dBm", systemImage: "antenna.radiowaves.left.and.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: ScooterSpacing.sm)
                        if controller.isConnected && controller.connectedID == item.id {
                            Label("Connected", systemImage: "checkmark.circle.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(ScooterPalette.good)
                        }
                        if item.likelyW3Max {
                            badge("W3?", tint: ScooterPalette.good, accessibilityLabel: "Likely W3 Max")
                        }
                        if item.advertisesVoltix {
                            badge("FF60", tint: ScooterPalette.info, accessibilityLabel: "Uses Voltix FF60 protocol")
                        }
                    }
                }
            }
        }
    }

    private var dashboardSection: some View {
        Section {
            DashboardView(telemetry: controller.telemetry, isRecording: tripRecorder.isRecording)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            Button {
                controller.queryAll()
            } label: {
                Label("Refresh scooter info", systemImage: "arrow.clockwise")
            }
        }
    }

    private func badge(_ text: String, tint: Color, accessibilityLabel: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, ScooterSpacing.xs + ScooterSpacing.xxs)
            .padding(.vertical, ScooterSpacing.xxs)
            .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: ScooterRadius.sm, style: .continuous))
            .foregroundStyle(tint)
            .accessibilityLabel(Text(accessibilityLabel))
    }

    private var controlsSection: some View {
        Group {
            Section("Controls") {
                Stepper(value: $gear, in: 0...3) { Text("Gear: \(gear)  (works)") }
                    .onChange(of: gear) { value in controller.setGear(value) }
                Toggle("Light" + (controller.winners["light"] == nil ? " (experimental)" : ""), isOn: $lightOn)
                    .onChange(of: lightOn) { value in controller.setLight(value) }
                HStack {
                    Stepper(value: $speedLimitKmh, in: 6...40) { Text("Speed limit: \(speedLimitKmh) km/h (exp.)") }
                    Button("Set") { controller.setSpeedLimit(speedLimitKmh) }
                }
                Toggle("Cruise control (exp.)", isOn: $cruiseOn)
                    .onChange(of: cruiseOn) { value in controller.setCruise(value) }
                Button("Lock (exp.)") { controller.lock() }
                HStack {
                    TextField("4-digit code (optional)", text: $unlockCode).keyboardType(.numberPad)
                    Button("Unlock (exp.)") { controller.unlock(pwd: unlockCode.isEmpty ? nil : unlockCode) }
                }
            }
            Section("More settings (experimental)") {
                Toggle("Zero-start (off = kick to start)", isOn: $zeroStart)
                    .onChange(of: zeroStart) { v in controller.setStartMode(zeroStart: v) }
                Toggle("Display in miles", isOn: $miles)
                    .onChange(of: miles) { v in controller.setUnits(miles: v) }
                Stepper(value: $eBrake, in: 0...3) { Text("Electronic brake: \(eBrake)") }
                    .onChange(of: eBrake) { v in controller.setEBrake(v) }
                Stepper(value: $brightness, in: 1...5) { Text("Display brightness: \(brightness)") }
                    .onChange(of: brightness) { v in controller.setGaugeBrightness(v) }
                Text("Not in the Voltix protocol: horn. Tap the title 5× for the Debug panel to test light and speed shapes.")
                    .font(.footnote).foregroundColor(.secondary)
            }
        }
    }

    private var identifyHelpSection: some View {
        Section("Find your scooter") {
            Text("Stem sticker: serial \(ScooterIdentity.exampleSerial) (Voltix bind QR). BLE name may include W3MAX or part of that serial—not “HopCycle”.")
            Text("1. Power the scooter on (display awake). BLE is often off when fully asleep.")
            Text("2. Leave Scooters only (FF60) selected and stand within ~2 m.")
            Text("3. Prefer rows tagged W3? or strongest dBm. Wrong device? Disconnect and try the next.")
            Text("You do not need the Voltix app or bind QR for this client—it speaks FF60 directly.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }
}
