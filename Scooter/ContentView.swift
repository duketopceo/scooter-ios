import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: ScooterController
    @EnvironmentObject private var tripRecorder: TripRecorder
    @AppStorage("preferMiles") private var preferMiles = false
    @State private var gear = 1
    @State private var speedLimitKmh = 25
    @State private var cruiseOn = false
    @State private var lightOn = false
    @State private var unlockCode = ""
    @State private var showDebug = false
    @State private var titleTaps = 0
    @State private var zeroStart = false
    @State private var scooterDisplayMiles = false
    @State private var eBrake = 1
    @State private var brightness = 3
    @State private var showMoreControls = false
    @State private var showDetails = false

    var body: some View {
        NavigationStack {
            ZStack {
                ScooterBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: ScooterSpacing.lg) {
                        connectionCard
                        if controller.isScanning && controller.discovered.isEmpty && !controller.isConnecting {
                            scanningEmptyCard
                        }
                        if !controller.isConnected && !controller.discovered.isEmpty {
                            discoveredCard
                        }
                        if controller.isConnected {
                            DashboardView(
                                telemetry: controller.telemetry,
                                isRecording: tripRecorder.isRecording,
                                preferMiles: preferMiles
                            )
                            rideCard
                            primaryControlsCard
                            moreControlsCard
                        }
                        if !controller.isConnecting {
                            detailsCard
                        }
                    }
                    .padding(.horizontal, ScooterSpacing.lg)
                    .padding(.top, ScooterSpacing.sm)
                    .padding(.bottom, ScooterSpacing.xl)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    guard controller.isConnected else { return }
                    controller.queryAll()
                }
            }
            .navigationTitle("W3 Max")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("W3 Max")
                        .font(.headline)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            titleTaps += 1
                            if titleTaps >= 5 {
                                titleTaps = 0
                                showDebug = true
                            }
                        }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        controller.queryAll()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(!controller.isConnected)
                    .accessibilityLabel("Refresh scooter info")
                }
            }
            .sheet(isPresented: $showDebug) { DebugView(controller: controller) }
            .onChange(of: controller.telemetry.lightOn) { value in
                if controller.isConnected { lightOn = value }
            }
            .onChange(of: controller.isConnected) { connected in
                if connected {
                    lightOn = controller.telemetry.lightOn
                } else {
                    tripRecorder.cancelPendingStart()
                }
            }
        }
    }

    // MARK: - Connection

    private var connectionTint: Color {
        if controller.isConnected { return ScooterPalette.good }
        if controller.isConnecting { return ScooterPalette.accent }
        if controller.isScanning { return ScooterPalette.info }
        return .secondary
    }

    private var connectionIcon: String {
        if controller.isConnected { return "bolt.circle.fill" }
        if controller.isConnecting { return "arrow.triangle.2.circlepath" }
        if controller.isScanning { return "dot.radiowaves.left.and.right" }
        return "bolt.circle"
    }

    private var connectionTitle: String {
        if controller.isConnected { return "Connected" }
        if controller.isConnecting { return "Connecting" }
        if controller.isScanning { return "Scanning" }
        return "Not connected"
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.lg) {
            HStack(alignment: .center, spacing: ScooterSpacing.md) {
                ZStack {
                    Circle()
                        .fill(connectionTint.opacity(0.18))
                    Image(systemName: connectionIcon)
                        .font(.headline)
                        .foregroundStyle(connectionTint)
                }
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                    Text(connectionTitle)
                        .font(.headline)
                    Text(controller.status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: ScooterSpacing.sm)

                if controller.isConnected {
                    badge("FF60", tint: ScooterPalette.info, accessibilityLabel: "Voltix FF60 connection")
                } else if controller.isConnecting {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(Text("Connecting"))
                }
            }

            if controller.isConnecting {
                Button {
                    controller.disconnect()
                } label: {
                    Label("Cancel connection", systemImage: "xmark")
                }
                .buttonStyle(ScooterGlassButtonStyle(foreground: .primary, expands: true))
            } else if controller.isConnected {
                Button {
                    controller.disconnect()
                } label: {
                    Label("Disconnect", systemImage: "bolt.slash")
                }
                .buttonStyle(ScooterGlassButtonStyle(foreground: ScooterPalette.critical, expands: true))
            } else {
                Button {
                    controller.isScanning ? controller.stopScan() : controller.startScan()
                } label: {
                    Label(
                        controller.isScanning ? "Stop scan" : "Scan for scooter",
                        systemImage: controller.isScanning ? "stop.fill" : "dot.radiowaves.left.and.right"
                    )
                }
                .buttonStyle(ScooterGlassButtonStyle(foreground: .black, prominent: true, expands: true))
                .disabled(controller.isConnecting || !controller.bluetoothReady)
                .opacity(controller.bluetoothReady ? 1 : 0.48)
            }

            if !controller.isConnected && !controller.isConnecting {
                VStack(alignment: .leading, spacing: ScooterSpacing.xs) {
                    Text("SCAN FILTER")
                        .font(.caption2.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                    Picker("Scan filter", selection: Binding(
                        get: { controller.scanFilter },
                        set: { controller.setScanFilter($0) }
                    )) {
                        ForEach(ScanFilter.allCases, id: \.self) { mode in
                            Text(scanFilterTitle(mode)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(controller.isConnecting)
                }
            }

            if let message = controller.bluetoothError {
                errorView(message)
            }

            if let fav = controller.savedFavorite, !controller.isConnected, !controller.isConnecting {
                HStack(spacing: ScooterSpacing.xs) {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.yellow)
                    Text("Auto-connects to \(fav.displayName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if controller.isConnected {
                if controller.isCurrentConnectionFavorite {
                    Label("My scooter", systemImage: "star.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.yellow)
                } else {
                    Button {
                        controller.saveFavoriteFromCurrentConnection()
                    } label: {
                        Label("Save as my scooter", systemImage: "star")
                    }
                    .buttonStyle(ScooterGlassButtonStyle(compact: true))
                }
            }
        }
        .padding(ScooterSpacing.lg)
        .scooterGlass()
    }

    private func scanFilterTitle(_ filter: ScanFilter) -> String {
        switch filter {
        case .voltixOnly: return "FF60 only"
        case .allNamed: return "All named"
        }
    }

    @ViewBuilder
    private func errorView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.sm) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(ScooterPalette.critical)
                .fixedSize(horizontal: false, vertical: true)
            if message.localizedCaseInsensitiveContains("permission") {
                Button("Open app settings") {
                    openAppSettings()
                }
                .buttonStyle(ScooterGlassButtonStyle(compact: true))
            } else if message.localizedCaseInsensitiveContains("Bluetooth is off") {
                Text("Turn Bluetooth on, then rescan.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(ScooterSpacing.md)
        .background(
            ScooterPalette.critical.opacity(0.10),
            in: RoundedRectangle(cornerRadius: ScooterRadius.tile, style: .continuous)
        )
    }

    private var scanningEmptyCard: some View {
        HStack(spacing: ScooterSpacing.md) {
            ProgressView()
            VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                Text("Looking for your scooter")
                    .font(.subheadline.weight(.semibold))
                Text("Turn it on and stay close.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(ScooterSpacing.lg)
        .scooterGlass()
    }

    private var discoveredCard: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.sm) {
            HStack {
                Text("Nearby")
                    .font(.headline)
                Spacer()
                Text("\(controller.discovered.count)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, ScooterSpacing.sm)
                    .padding(.vertical, ScooterSpacing.xs)
                    .scooterGlassPill(tint: ScooterPalette.info)
            }

            ForEach(Array(controller.discovered.enumerated()), id: \.element.id) { index, item in
                Button {
                    controller.connect(item.peripheral)
                } label: {
                    HStack(spacing: ScooterSpacing.md) {
                        ZStack {
                            Circle()
                                .fill((item.likelyW3Max ? ScooterPalette.good : ScooterPalette.info).opacity(0.16))
                            Image(systemName: "bolt.circle.fill")
                                .foregroundStyle(item.likelyW3Max ? ScooterPalette.good : ScooterPalette.info)
                        }
                        .frame(width: 36, height: 36)
                        .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                            Text(item.displayName)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            HStack(spacing: ScooterSpacing.xs) {
                                if item.isSystemConnected {
                                    Text("Connected to this iPad")
                                        .font(.caption)
                                } else {
                                    Image(systemName: "antenna.radiowaves.left.and.right")
                                        .font(.caption2)
                                    Text("\(item.rssi) dBm")
                                        .font(.caption.monospacedDigit())
                                }
                                if item.likelyW3Max {
                                    badge("W3?", tint: ScooterPalette.good, accessibilityLabel: "Likely W3 Max")
                                }
                                if item.advertisesVoltix {
                                    badge("FF60", tint: ScooterPalette.info, accessibilityLabel: "Uses Voltix FF60 protocol")
                                }
                            }
                            .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: ScooterSpacing.sm)

                        if controller.isConnected && controller.connectedID == item.id {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(ScooterPalette.good)
                                .accessibilityLabel(Text("Connected"))
                        } else if controller.isConnecting && controller.connectedID == item.id {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, ScooterSpacing.md)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        Color.primary.opacity(0.045),
                        in: RoundedRectangle(cornerRadius: ScooterRadius.tile, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: ScooterRadius.tile, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(controller.isConnecting)
                .opacity(controller.isConnecting && controller.connectedID != item.id ? 0.55 : 1)

                if index < controller.discovered.count - 1 {
                    Divider()
                        .opacity(0.45)
                        .padding(.horizontal, ScooterSpacing.xs)
                }
            }
        }
        .padding(ScooterSpacing.lg)
        .scooterGlass()
    }

    // MARK: - Ride

    private var rideCard: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.md) {
            HStack {
                Label("Ride", systemImage: "map.fill")
                    .font(.headline)
                Spacer()
                if tripRecorder.isRecording {
                    Label("REC", systemImage: "record.circle.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(ScooterPalette.critical)
                        .padding(.horizontal, ScooterSpacing.sm)
                        .padding(.vertical, ScooterSpacing.xs)
                        .scooterGlassPill(tint: ScooterPalette.critical)
                }
            }

            if tripRecorder.isRecording {
                Button(role: .destructive) {
                    tripRecorder.endRide()
                } label: {
                    Label("End ride", systemImage: "stop.fill")
                }
                .buttonStyle(ScooterGlassButtonStyle(
                    tint: ScooterPalette.critical,
                    foreground: .white,
                    prominent: true,
                    expands: true
                ))
            } else {
                Button {
                    tripRecorder.startRide()
                } label: {
                    Label("Start ride", systemImage: "play.fill")
                }
                .buttonStyle(ScooterGlassButtonStyle(foreground: .black, prominent: true, expands: true))
            }

            if let err = tripRecorder.locationError {
                Label(err, systemImage: "location.slash.fill")
                    .font(.caption)
                    .foregroundStyle(ScooterPalette.critical)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Routes stay on this device.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(ScooterSpacing.lg)
        .scooterGlass()
    }

    // MARK: - Controls

    private var primaryControlsCard: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.lg) {
            Text("Controls")
                .font(.headline)

            VStack(alignment: .leading, spacing: ScooterSpacing.sm) {
                HStack {
                    Label("Gear", systemImage: "gearshape.fill")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(gear)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(ScooterPalette.accent)
                }
                Picker("Gear", selection: $gear) {
                    ForEach(0...3, id: \.self) { value in
                        Text("\(value)").tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .onChange(of: gear) { value in controller.setGear(value) }
            }

            Divider().opacity(0.45)

            Toggle(isOn: Binding(
                get: { lightOn },
                set: { newValue in
                    lightOn = newValue
                    controller.setLight(newValue)
                }
            )) {
                VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                    Label("Light", systemImage: "lightbulb.fill")
                        .font(.subheadline.weight(.semibold))
                    if controller.winners["light"] == nil {
                        Text("Experimental")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .tint(ScooterPalette.accent)

            Divider().opacity(0.45)

            VStack(alignment: .leading, spacing: ScooterSpacing.sm) {
                HStack(spacing: ScooterSpacing.sm) {
                    Label("Speed limit", systemImage: "gauge")
                        .font(.subheadline.weight(.semibold))
                    badge("EXP", tint: .secondary, accessibilityLabel: "Experimental")
                    Spacer()
                    Text(speedLimitLabel)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(ScooterPalette.accent)
                }
                HStack(spacing: ScooterSpacing.md) {
                    Slider(
                        value: Binding(
                            get: { Double(speedLimitKmh) },
                            set: { speedLimitKmh = Int($0.rounded()) }
                        ),
                        in: 6...40,
                        step: 1
                    )
                    .tint(ScooterPalette.accent)
                    .accessibilityLabel(Text("Speed limit"))
                    .accessibilityValue(Text(speedLimitLabel))

                    Button("Set") {
                        controller.setSpeedLimit(speedLimitKmh)
                    }
                    .buttonStyle(ScooterGlassButtonStyle(compact: true))
                }
            }
        }
        .padding(ScooterSpacing.lg)
        .scooterGlass()
    }

    private var speedLimitLabel: String {
        if preferMiles {
            return String(format: "%.0f mph", Double(speedLimitKmh) / 1.609)
        }
        return "\(speedLimitKmh) km/h"
    }

    private var moreControlsCard: some View {
        DisclosureGroup(isExpanded: $showMoreControls) {
            VStack(alignment: .leading, spacing: ScooterSpacing.lg) {
                Toggle("Cruise control (exp.)", isOn: $cruiseOn)
                    .tint(ScooterPalette.accent)
                    .onChange(of: cruiseOn) { value in controller.setCruise(value) }

                VStack(alignment: .leading, spacing: ScooterSpacing.sm) {
                    TextField("4-digit code (optional)", text: $unlockCode)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel(Text("Unlock code"))
                    HStack(spacing: ScooterSpacing.sm) {
                        Button {
                            controller.lock()
                        } label: {
                            Label("Lock", systemImage: "lock.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(ScooterGlassButtonStyle(compact: true, expands: true))

                        Button {
                            controller.unlock(pwd: unlockCode.isEmpty ? nil : unlockCode)
                        } label: {
                            Label("Unlock", systemImage: "lock.open.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(ScooterGlassButtonStyle(compact: true, expands: true))
                    }
                }

                Divider().opacity(0.45)

                Toggle("Zero-start (off = kick to start)", isOn: $zeroStart)
                    .tint(ScooterPalette.accent)
                    .onChange(of: zeroStart) { value in controller.setStartMode(zeroStart: value) }

                Toggle("Scooter display in miles (exp.)", isOn: $scooterDisplayMiles)
                    .tint(ScooterPalette.accent)
                    .onChange(of: scooterDisplayMiles) { value in controller.setUnits(miles: value) }

                Toggle("Show phone speed in mph", isOn: $preferMiles)
                    .tint(ScooterPalette.accent)

                Stepper(value: $eBrake, in: 0...3) {
                    Text("Electronic brake: \(eBrake)")
                }
                .onChange(of: eBrake) { value in controller.setEBrake(value) }

                Stepper(value: $brightness, in: 1...5) {
                    Text("Display brightness: \(brightness)")
                }
                .onChange(of: brightness) { value in controller.setGaugeBrightness(value) }
            }
            .padding(.top, ScooterSpacing.md)
        } label: {
            HStack(spacing: ScooterSpacing.sm) {
                Label("More controls", systemImage: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                badge("EXP", tint: .secondary, accessibilityLabel: "Experimental")
                Spacer(minLength: 0)
            }
        }
        .tint(ScooterPalette.accent)
        .padding(ScooterSpacing.lg)
        .scooterGlass()
    }

    // MARK: - Help

    private var detailsCard: some View {
        DisclosureGroup(isExpanded: $showDetails) {
            VStack(alignment: .leading, spacing: ScooterSpacing.sm) {
                if controller.isConnected {
                    Text("Battery, voltage, current, temperature, and speed limit come from live scooter frames. Speed while moving is not yet verified; check the scooter display before trusting it.")
                    Text("Horn is not supported. Tap W3 Max five times to open Debug.")
                } else {
                    Text("Power the scooter on and keep its display awake. Stay within 2 m. FF60 only matches W3 names and devices advertising FF60.")
                    Text("The Bluetooth name may include W3MAX or part of serial \(ScooterIdentity.exampleSerial). It will not say HopCycle.")
                    Text("Pick the strongest W3? row. If it is the wrong device, disconnect and try the next. The Voltix app and bind QR are not required.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, ScooterSpacing.sm)
        } label: {
            Label(controller.isConnected ? "Reading notes" : "How to find it", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))
        }
        .tint(ScooterPalette.accent)
        .padding(ScooterSpacing.lg)
        .scooterGlass()
    }

    private func badge(_ text: String, tint: Color, accessibilityLabel: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, ScooterSpacing.sm)
            .padding(.vertical, ScooterSpacing.xxs)
            .background(tint.opacity(0.14), in: Capsule())
            .foregroundStyle(tint)
            .accessibilityLabel(Text(accessibilityLabel))
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
