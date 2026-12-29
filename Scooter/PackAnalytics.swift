import Foundation

/// Anything that carries a timestamped battery reading from the scooter.
protocol PackSample {
    var timestamp: Date { get }
    var batteryPct: Int { get }
    var voltageV: Double? { get }
    var currentA: Double? { get }
    var tempC: Double? { get }
}

/// Summary of a ride or connected session. Battery delta is `end - start`, so a
/// discharge trip reports a negative value. Energy is the time integral of
/// voltage × current; intervals longer than `maxGap` are skipped rather than
/// pretending power was constant while the app was disconnected.
struct PackSummary: Equatable {
    let sampleCount: Int
    let startPct: Int?
    let endPct: Int?
    let deltaPct: Int?
    let duration: TimeInterval
    let startVoltage: Double?
    let endVoltage: Double?
    let minVoltage: Double?
    let maxVoltage: Double?
    let avgCurrentA: Double?
    let peakAbsCurrentA: Double?
    let minTempC: Double?
    let maxTempC: Double?
    let avgTempC: Double?
    let signedEnergyWh: Double?
    let averagePowerW: Double?
    let activeEnergySeconds: TimeInterval

    /// Positive means the battery gained charge; negative means it dropped.
    var percentChangePerHour: Double? {
        guard let deltaPct, duration >= 1 else { return nil }
        return Double(deltaPct) / (duration / 3600)
    }

    var voltageChange: Double? {
        guard let startVoltage, let endVoltage else { return nil }
        return endVoltage - startVoltage
    }

    var temperatureRangeC: Double? {
        guard let minTempC, let maxTempC else { return nil }
        return maxTempC - minTempC
    }
}

enum PackAnalytics {
    static let defaultMaxGap: TimeInterval = 30

    static func summary<S: PackSample>(_ samples: [S], maxGap: TimeInterval = defaultMaxGap) -> PackSummary {
        let ordered = samples.sorted { $0.timestamp < $1.timestamp }
        let voltages = ordered.compactMap(\.voltageV)
        let currents = ordered.compactMap(\.currentA)
        let temps = ordered.compactMap(\.tempC)

        var energyWh = 0.0
        var activeSeconds = 0.0
        if ordered.count >= 2 {
            for index in 1..<ordered.count {
                let previous = ordered[index - 1]
                let current = ordered[index]
                let dt = current.timestamp.timeIntervalSince(previous.timestamp)
                guard dt > 0, dt <= maxGap else { continue }
                guard let v0 = previous.voltageV, let v1 = current.voltageV,
                      let c0 = previous.currentA, let c1 = current.currentA else { continue }
                let averagePower = 0.5 * ((v0 * c0) + (v1 * c1))
                energyWh += averagePower * (dt / 3600.0)
                activeSeconds += dt
            }
        }

        let duration = ordered.first.flatMap { first in
            ordered.last.map { $0.timestamp.timeIntervalSince(first.timestamp) }
        } ?? 0

        let signedEnergyWh: Double? = activeSeconds > 0 ? energyWh : nil
        let averagePowerW: Double? = activeSeconds > 0 ? energyWh / (activeSeconds / 3600.0) : nil

        return PackSummary(
            sampleCount: ordered.count,
            startPct: ordered.first?.batteryPct,
            endPct: ordered.last?.batteryPct,
            deltaPct: ordered.first.flatMap { first in ordered.last.map { $0.batteryPct - first.batteryPct } },
            duration: duration,
            startVoltage: voltages.first,
            endVoltage: voltages.last,
            minVoltage: voltages.min(),
            maxVoltage: voltages.max(),
            avgCurrentA: currents.isEmpty ? nil : currents.reduce(0, +) / Double(currents.count),
            peakAbsCurrentA: currents.map { abs($0) }.max(),
            minTempC: temps.min(),
            maxTempC: temps.max(),
            avgTempC: temps.isEmpty ? nil : temps.reduce(0, +) / Double(temps.count),
            signedEnergyWh: signedEnergyWh,
            averagePowerW: averagePowerW,
            activeEnergySeconds: activeSeconds
        )
    }
}
