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

/// Connected-state dashboard card: speed, battery, status and experimental metrics.
/// Reads only `ScooterTelemetry`; the hosting view owns the controller and refresh action.
struct DashboardView: View {
    let telemetry: ScooterTelemetry
    let isRecording: Bool
    let preferMiles: Bool

    @ScaledMetric(relativeTo: .largeTitle) private var speedSize: CGFloat = 68

    private var batteryColor: Color { ScooterPalette.battery(telemetry.batteryPct) }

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
        if let v = telemetry.voltage { result.append(MetricTile(title: "Voltage", value: String(format: "%.2f", v), unit: "V")) }
        if let a = telemetry.currentA { result.append(MetricTile(title: "Current", value: String(format: "%.2f", a), unit: "A")) }
        if let c = telemetry.tempC { result.append(MetricTile(title: "Temp", value: String(format: "%.1f", c), unit: "°C")) }
        if let fw = telemetry.firmware, !fw.isEmpty { result.append(MetricTile(title: "Firmware", value: fw, unit: "")) }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.lg) {
            speedHeader
            batteryBar
            if telemetry.faultCode != 0 { faultBanner }
            if !chips.isEmpty { chipGrid }
            if !metrics.isEmpty { metricGrid }
            if let sn = telemetry.serial, !sn.isEmpty { serialRow(sn) }
            footer
        }
        .padding(ScooterSpacing.lg)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: ScooterRadius.lg, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ScooterRadius.lg, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.5), lineWidth: 0.5)
        )
        .accessibilityElement(children: .contain)
    }

    private var speedHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                Text(DashboardUnits.primarySpeed(kmh: telemetry.speedKmh, preferMiles: preferMiles))
                    .font(.system(size: speedSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .accessibilityLabel(Text(DashboardUnits.accessibilitySpeed(kmh: telemetry.speedKmh, preferMiles: preferMiles)))
                Text(preferMiles ? "mph" : "km/h")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: ScooterSpacing.sm)
            VStack(alignment: .trailing, spacing: ScooterSpacing.xxs) {
                Text(DashboardUnits.secondarySpeed(kmh: telemetry.speedKmh, preferMiles: preferMiles))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                Text(preferMiles ? "km/h" : "mph")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var batteryBar: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.sm) {
            HStack(spacing: ScooterSpacing.xs) {
                Image(systemName: ScooterPalette.batterySymbol(telemetry.batteryPct))
                    .foregroundStyle(batteryColor)
                    .accessibilityHidden(true)
                Text("\(telemetry.batteryPct)%")
                    .font(.headline)
                    .monospacedDigit()
                Spacer()
                Text("Battery")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                    Capsule()
                        .fill(batteryColor)
                        .frame(width: max(8, geometry.size.width * CGFloat(min(max(telemetry.batteryPct, 0), 100)) / 100))
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private var faultBanner: some View {
        HStack(spacing: ScooterSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(ScooterPalette.warning)
            Text("Fault code \(String(format: "0x%02X", telemetry.faultCode))")
                .font(.subheadline.weight(.semibold))
            Spacer()
        }
        .padding(ScooterSpacing.md)
        .background(ScooterPalette.warning.opacity(0.15), in: RoundedRectangle(cornerRadius: ScooterRadius.sm, style: .continuous))
    }

    private var chipGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: ScooterSpacing.sm, alignment: .leading)],
                  alignment: .leading, spacing: ScooterSpacing.sm) {
            ForEach(chips) { chip in
                Label(chip.label, systemImage: chip.icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(chip.tint)
                    .padding(.horizontal, ScooterSpacing.sm)
                    .padding(.vertical, ScooterSpacing.xs)
                    .background(chip.tint.opacity(0.12), in: Capsule())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var metricGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: ScooterSpacing.sm)],
                  alignment: .leading, spacing: ScooterSpacing.sm) {
            ForEach(metrics) { metric in
                VStack(alignment: .leading, spacing: ScooterSpacing.xxs) {
                    Text(metric.title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: ScooterSpacing.xxs) {
                        Text(metric.value)
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if !metric.unit.isEmpty {
                            Text(metric.unit).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(ScooterSpacing.sm)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: ScooterRadius.sm, style: .continuous))
            }
        }
    }

    private func serialRow(_ serial: String) -> some View {
        HStack {
            Text("Serial").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(serial).font(.caption.monospaced()).textSelection(.enabled)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: ScooterSpacing.xs) {
            if let updated = telemetry.lastUpdate {
                HStack(spacing: ScooterSpacing.xs) {
                    Image(systemName: "clock").font(.caption2).accessibilityHidden(true)
                    Text("Updated \(updated, style: .relative) ago")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("No telemetry yet. The app retries with a second poll shape after 4 s.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Provisional readings. Check the scooter's own display before trusting them.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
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
    var id: String { title }
}
