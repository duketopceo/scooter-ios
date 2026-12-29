import Foundation

/// One automatic reading while the scooter is connected outside a recorded ride.
struct EnergySample: Codable, Equatable, PackSample {
    let timestamp: Date
    let batteryPct: Int
    let voltageV: Double?
    let currentA: Double?
    let tempC: Double?
    let speedKmh: Double
    let gear: Int?
}

enum EnergySessionKind: String, Codable {
    case charging
    case discharging
    case idle
    case unclear
}

struct EnergySession: Codable, Identifiable, Equatable {
    let id: UUID
    let startedAt: Date
    var endedAt: Date
    var samples: [EnergySample]

    var summary: PackSummary { PackAnalytics.summary(samples) }

    /// Inferred from battery change, then voltage trend, then current. Current
    /// direction while charging is not hardware-verified, so UI labels this inferred.
    var inferredKind: EnergySessionKind {
        let summary = self.summary
        if let delta = summary.deltaPct {
            if delta >= 1 { return .charging }
            if delta <= -1 { return .discharging }
        }
        if let voltageChange = summary.voltageChange {
            if voltageChange >= 0.15 { return .charging }
            if voltageChange <= -0.15 { return .discharging }
        }
        if let energy = summary.signedEnergyWh, abs(energy) >= 0.5 { return .unclear }
        return .idle
    }

    var isWorthSaving: Bool {
        guard samples.count >= 2 else { return false }
        let summary = self.summary
        guard summary.duration >= 60 else { return false }
        if abs(summary.deltaPct ?? 0) >= 1 { return true }
        if abs(summary.signedEnergyWh ?? 0) >= 0.5 { return true }
        if abs(summary.voltageChange ?? 0) >= 0.1 { return true }
        return false
    }
}

enum PackFormatting {
    static func percentChange(_ deltaPct: Int) -> String {
        if deltaPct > 0 { return "+\(deltaPct)%" }
        return "\(deltaPct)%"
    }

    static func percentPerHour(_ rate: Double) -> String {
        String(format: "%+.1f%%/h", rate)
    }

    static func percentDropPerKm(_ rate: Double) -> String {
        String(format: "%.1f%%/km", rate)
    }

    static func energyWh(_ wh: Double) -> String {
        String(format: "%.1f Wh", wh)
    }

    static func signedEnergyWh(_ wh: Double) -> String {
        String(format: "%+.1f Wh", wh)
    }

    static func whPerKm(_ value: Double) -> String {
        String(format: "%.1f Wh/km", value)
    }

    static func watts(_ value: Double) -> String {
        if abs(value) >= 1000 { return String(format: "%.2f kW", value / 1000) }
        return String(format: "%.1f W", value)
    }

    static func signedWatts(_ value: Double) -> String {
        if abs(value) >= 1000 { return String(format: "%+.2f kW", value / 1000) }
        return String(format: "%+.1f W", value)
    }

    static func voltage(_ value: Double) -> String {
        String(format: "%.2f V", value)
    }

    static func temperature(_ value: Double) -> String {
        String(format: "%.0f °C", value)
    }

    static func amps(_ value: Double) -> String {
        String(format: "%.2f A", value)
    }

    static func duration(_ duration: TimeInterval) -> String {
        if duration >= 3600 {
            let hours = Int(duration) / 3600
            let minutes = (Int(duration) % 3600) / 60
            return "\(hours) h \(minutes) min"
        }
        return TripFormatting.duration(duration)
    }
}
