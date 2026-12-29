import SwiftUI

/// Unit formatting shared by the dashboard and its tests.
enum DashboardUnits {
    static func primarySpeed(kmh: Double, preferMiles: Bool) -> String {
        String(format: "%.1f", preferMiles ? kmh / 1.609 : kmh)
    }

    static func secondarySpeed(kmh: Double, preferMiles: Bool) -> String {
        String(format: "%.1f", preferMiles ? kmh : kmh / 1.609)
    }

    static func limitLabel(kmh: Int, preferMiles: Bool) -> String {
        if preferMiles {
            return String(format: "Limit %.0f mph", (Double(kmh) / 1.609).rounded())
        }
        return "Limit \(kmh) km/h"
    }

    static func accessibilitySpeed(kmh: Double, preferMiles: Bool) -> String {
        if preferMiles {
            return "Speed \(primarySpeed(kmh: kmh, preferMiles: true)) miles per hour"
        }
        return "Speed \(primarySpeed(kmh: kmh, preferMiles: false)) kilometers per hour"
    }
}

/// Connected-state dashboard: a glass speed and battery cluster with compact metric tiles.
/// Reads only `ScooterTelemetry`; the hosting view owns the controller and refresh action.
struct DashboardView: View {
    let telemetry: ScooterTelemetry
    let isRecording: Bool
    let preferMiles: Bool

    @ScaledMetric(relativeTo: .largeTitle) private var speedSize: CGFloat = 66

    private var batteryColor: Color { ScooterPalette.battery(telemetry.batteryPct) }

    private var batteryPct: Int {
        min(max(telemetry.batteryPct, 0), 100)
    }

    private var chips: [StatusChip] {
        var result: [StatusChip] = []
        if isRecording {
            result.append(StatusChip(icon: "record.circle.fill", label: "Recording", tint: ScooterPalette.critical))
        }
        if telemetry.charging {
            result.append(StatusChip(icon: "bolt.fill", label: "Charging", tint: ScooterPalette.good))
        }
        if telemetry.locked {
            result.append(StatusChip(icon: "lock.fill", label: "Locked", tint: .secondary))
        }
        if telemetry.cruiseOn {
            result.append(StatusChip(icon: "speedometer", label: "Cruise", tint: ScooterPalette.info))
        }
        if let limit = telemetry.speedLimitKmh {
            result.append(StatusChip(icon: "gauge", label: DashboardUnits.limitLabel(kmh: limit, preferMiles: preferMiles), tint: .secondary))
        }
        return result
    }

    private var metrics: [MetricTile] {
        var result: [MetricTile] = []
        if let v = telemetry.voltage {
            result.append(MetricTile(title: "Voltage", value: String(format: "%.2f", v), unit: "V", icon: "bolt.fill", tint: ScooterPalette.warning))
        }
        if let a = telemetry.currentA {
            result.append(MetricTile(title: "Current", value: String(format: "%.2f", a), unit: "A", icon: "waveform.path.ecg", tint: ScooterPalette.info))
        }
        if let c = telemetry.tempC {
            result.append(MetricTile(title: "Temp", value: String(format: "%.1f", c), unit: "°C", icon: "thermometer.medium", tint: ScooterPalette.warning))
        }
        if let fw = telemetry.firmware, !fw.isEmpty {
            result.append(MetricTile(title: "Firmware", value: fw, unit: "", icon: "cpu", tint: ScooterPalette.accent))
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.md) {
            speedBatteryCard
            if telemetry.faultCode != 0 { faultBanner }
            if !chips.isEmpty { chipGrid }
            if !metrics.isEmpty { metricsSection }
            if let sn = telemetry.serial, !sn.isEmpty { serialRow(sn) }
            footer
        }
        .accessibilityElement(children: .contain)
    }

    private var speedBatteryCard: some View {
        HStack(alignment: .center, spacing: ScooterSpacing.lg) {
            VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                Text("SPEED")
                    .font(.caption2.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: ScooterSpacing.xs) {
                    Text(DashboardUnits.primarySpeed(kmh: telemetry.speedKmh, preferMiles: preferMiles))
                        .font(.system(size: speedSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.45)
                        .lineLimit(1)
                        .accessibilityLabel(Text(DashboardUnits.accessibilitySpeed(kmh: telemetry.speedKmh, preferMiles: preferMiles)))
                    Text(preferMiles ? "mph" : "km/h")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: ScooterSpacing.xs) {
                    Image(systemName: "speedometer")
                        .font(.caption)
                        .foregroundStyle(ScooterPalette.accent)
                    Text(DashboardUnits.secondarySpeed(kmh: telemetry.speedKmh, preferMiles: preferMiles))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                    Text(preferMiles ? "km/h" : "mph")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
            }
            Spacer(minLength: ScooterSpacing.sm)
            batteryRing
        }
        .padding(ScooterSpacing.lg)
        .scooterGlass()
    }

    private var batteryRing: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.11), lineWidth: 9)
            Circle()
                .trim(from: 0, to: CGFloat(batteryPct) / 100)
                .stroke(batteryColor, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 1) {
                Image(systemName: ScooterPalette.batterySymbol(batteryPct))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(batteryColor)
                Text("\(batteryPct)%")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                Text("Battery")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 96, height: 96)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Battery \(batteryPct) percent"))
    }

    private var faultBanner: some View {
        HStack(spacing: ScooterSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(ScooterPalette.warning)
            VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                Text("Fault code \(String(format: "0x%02X", telemetry.faultCode))")
                    .font(.subheadline.weight(.semibold))
                Text("Check the scooter display.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(ScooterSpacing.md)
        .scooterGlass(cornerRadius: ScooterRadius.tile, tint: ScooterPalette.warning)
        .overlay(
            RoundedRectangle(cornerRadius: ScooterRadius.tile, style: .continuous)
                .strokeBorder(ScooterPalette.warning.opacity(0.38), lineWidth: 0.8)
        )
    }

    private var chipGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 112), spacing: ScooterSpacing.sm, alignment: .leading)],
            alignment: .leading,
            spacing: ScooterSpacing.sm
        ) {
            ForEach(chips) { chip in
                Label(chip.label, systemImage: chip.icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(chip.tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, ScooterSpacing.md)
                    .padding(.vertical, ScooterSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .scooterGlassPill(tint: chip.tint)
            }
        }
    }

    private var metricsGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 128), spacing: 10)],
            spacing: 10
        ) {
            ForEach(metrics) { metric in
                VStack(alignment: .leading, spacing: ScooterSpacing.sm) {
                    HStack(spacing: ScooterSpacing.xs) {
                        Image(systemName: metric.icon)
                            .foregroundStyle(metric.tint)
                        Text(metric.title)
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(metric.value)
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                        if !metric.unit.isEmpty {
                            Text(metric.unit)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(ScooterSpacing.md)
                .scooterGlass(cornerRadius: ScooterRadius.tile)
            }
        }
    }

    @ViewBuilder
    private var metricsSection: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                metricsGrid
            }
        } else {
            metricsGrid
        }
    }

    private func serialRow(_ serial: String) -> some View {
        HStack(spacing: ScooterSpacing.sm) {
            Text("Serial")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: ScooterSpacing.sm)
            Text(serial)
                .font(.caption.monospaced())
                .textSelection(.enabled)
        }
        .padding(.horizontal, ScooterSpacing.xs)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.xs) {
            if let updated = telemetry.lastUpdate {
                HStack(spacing: ScooterSpacing.xs) {
                    Image(systemName: "clock")
                        .font(.caption2)
                        .accessibilityHidden(true)
                    Text("Updated")
                        .font(.caption)
                    Text(updated, style: .relative)
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
            } else {
                Label("Waiting for telemetry", systemImage: "waveform.path.ecg")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Live W3 Max telemetry")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, ScooterSpacing.xs)
        .accessibilityElement(children: .combine)
    }
}

private struct StatusChip: Identifiable {
    let icon: String
    let label: String
    let tint: Color
    var id: String { label }
}

private struct MetricTile: Identifiable {
    let title: String
    let value: String
    let unit: String
    let icon: String
    let tint: Color
    var id: String { title }
}
