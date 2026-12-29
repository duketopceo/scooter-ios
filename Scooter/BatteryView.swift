import SwiftUI

struct BatteryView: View {
    @EnvironmentObject private var tripStore: TripStore
    @EnvironmentObject private var energyStore: EnergyStore

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if tripStore.trips.isEmpty {
                        Text("No rides yet. Start a ride on the Scooter tab to log battery drop, voltage, current, and temperature once per second.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(tripStore.trips) { trip in
                            NavigationLink {
                                TripDetailView(trip: trip)
                            } label: {
                                TripBatteryRow(trip: trip)
                            }
                        }
                    }
                } header: {
                    Text("Rides")
                } footer: {
                    Text("Rides capture one sample per second while Start ride is active. Percent per km uses GPS distance; pack energy integrates voltage × current.")
                }

                Section {
                    if energyStore.sessions.isEmpty {
                        Text("No saved sessions yet. Keep the app connected while charging; it samples every 5 seconds outside rides and saves noticeable charge or discharge.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(energyStore.sessions) { session in
                            NavigationLink {
                                EnergySessionDetailView(session: session)
                            } label: {
                                EnergySessionRow(session: session)
                            }
                        }
                        .onDelete(perform: deleteSessions)
                    }
                } header: {
                    Text("Charging and connected sessions")
                } footer: {
                    Text("Charging is inferred from rising battery or voltage. Current direction during charging is not hardware-verified. Reported temperature may be controller, not cell, temperature. Gaps over 30 seconds are excluded from energy.")
                }
            }
            .navigationTitle("Battery")
        }
    }

    private func deleteSessions(at offsets: IndexSet) {
        for index in offsets {
            energyStore.delete(id: energyStore.sessions[index].id)
        }
    }
}

private struct TripBatteryRow: View {
    let trip: TripRecord

    var body: some View {
        let summary = trip.packSummary
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(trip.startedAt, style: .date)
                    .font(.headline)
                Spacer()
                Text(TripFormatting.distance(trip.distanceMeters))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let start = summary.startPct, let end = summary.endPct {
                Text("\(start)% → \(end)%  (\(PackFormatting.percentChange(end - start)))")
                    .font(.subheadline.monospacedDigit())
                HStack(spacing: 10) {
                    if let rate = summary.percentChangePerHour {
                        Text(PackFormatting.percentPerHour(rate))
                    }
                    if let dropPerKm = trip.percentDropPerKm {
                        Text(PackFormatting.percentDropPerKm(dropPerKm))
                    }
                    if let temp = summary.avgTempC {
                        Text("Avg \(PackFormatting.temperature(temp))")
                    }
                    if let whPerKm = trip.energyWhPerKm {
                        Text(PackFormatting.whPerKm(whPerKm))
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            } else {
                Text("No battery samples")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct EnergySessionRow: View {
    let session: EnergySession

    private var kindTitle: String {
        switch session.inferredKind {
        case .charging: return "Charging (inferred)"
        case .discharging: return "Discharging (inferred)"
        case .unclear: return "Current flow (direction unclear)"
        case .idle: return "Connected / idle"
        }
    }

    private var kindIcon: String {
        switch session.inferredKind {
        case .charging: return "bolt.fill"
        case .discharging: return "arrow.down.circle.fill"
        case .unclear: return "bolt.circle"
        case .idle: return "battery.75"
        }
    }

    var body: some View {
        let summary = session.summary
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(kindTitle, systemImage: kindIcon)
                    .font(.headline)
                Spacer()
                Text(PackFormatting.duration(summary.duration))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let start = summary.startPct, let end = summary.endPct {
                Text("\(start)% → \(end)%  (\(PackFormatting.percentChange(end - start)))")
                    .font(.subheadline.monospacedDigit())
            }
            HStack(spacing: 10) {
                if let rate = summary.percentChangePerHour {
                    Text("\(PackFormatting.percentPerHour(rate))")
                }
                if let power = summary.averagePowerW {
                    Text("Avg \(PackFormatting.signedWatts(power))")
                }
                if let temp = summary.avgTempC {
                    Text(PackFormatting.temperature(temp))
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct EnergySessionDetailView: View {
    let session: EnergySession

    var body: some View {
        let summary = session.summary
        List {
            Section("Session") {
                LabeledContent("Started") {
                    Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                }
                LabeledContent("Duration") { Text(PackFormatting.duration(summary.duration)) }
                LabeledContent("Samples") { Text("\(summary.sampleCount)") }
                LabeledContent("Battery") {
                    if let start = summary.startPct, let end = summary.endPct {
                        Text("\(start)% → \(end)% (\(PackFormatting.percentChange(end - start)))")
                    } else {
                        Text("—")
                    }
                }
                if let rate = summary.percentChangePerHour {
                    LabeledContent("Average battery rate") {
                        Text(PackFormatting.percentPerHour(rate))
                    }
                }
            }

            Section("Electrical") {
                LabeledContent("Voltage") {
                    if let start = summary.startVoltage, let end = summary.endVoltage {
                        Text("\(PackFormatting.voltage(start)) → \(PackFormatting.voltage(end))")
                    } else {
                        Text("—")
                    }
                }
                if let average = summary.avgCurrentA {
                    LabeledContent("Average current") { Text(PackFormatting.amps(average)) }
                }
                if let peak = summary.peakAbsCurrentA {
                    LabeledContent("Peak current magnitude") { Text(PackFormatting.amps(peak)) }
                }
                if let energy = summary.signedEnergyWh {
                    LabeledContent("Signed energy (∫V×I dt)") {
                        Text(PackFormatting.signedEnergyWh(energy))
                    }
                }
                if let power = summary.averagePowerW {
                    LabeledContent("Average signed power") {
                        Text(PackFormatting.signedWatts(power))
                    }
                }
                LabeledContent("Energy-covered time") {
                    Text(PackFormatting.duration(summary.activeEnergySeconds))
                }
            }

            Section("Reported temperature") {
                if let average = summary.avgTempC, let low = summary.minTempC, let high = summary.maxTempC {
                    LabeledContent("Average") { Text(PackFormatting.temperature(average)) }
                    LabeledContent("Range") {
                        Text("\(PackFormatting.temperature(low)) – \(PackFormatting.temperature(high))")
                    }
                } else {
                    Text("No temperature readings")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Text("Charging is inferred from battery and voltage change. Current sign during charging is not yet verified. Energy skips gaps longer than 30 seconds.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(session.startedAt.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
    }
}
