import Combine
import Foundation

/// Records electrical readings while connected and not recording a ride.
/// Sampling is throttled to 5 s. A gap over 60 s or a disconnect closes the session.
final class EnergyLogger: ObservableObject {
    private let store: EnergyStore
    private weak var controller: ScooterController?
    private weak var tripRecorder: TripRecorder?
    private var cancellables = Set<AnyCancellable>()
    private var open: EnergySession?
    private var lastPersistedAt: Date?

    private let sampleInterval: TimeInterval = 5
    private let sessionGap: TimeInterval = 60
    private let persistInterval: TimeInterval = 30

    init(store: EnergyStore) {
        self.store = store
    }

    func bind(controller: ScooterController, tripRecorder: TripRecorder) {
        guard cancellables.isEmpty else { return }
        self.controller = controller
        self.tripRecorder = tripRecorder

        controller.$telemetry
            .sink { [weak self] telemetry in self?.ingest(telemetry) }
            .store(in: &cancellables)

        controller.$isConnected
            .removeDuplicates()
            .sink { [weak self] connected in if !connected { self?.finishOpen() } }
            .store(in: &cancellables)

        tripRecorder.$isRecording
            .removeDuplicates()
            .sink { [weak self] recording in if recording { self?.finishOpen() } }
            .store(in: &cancellables)
    }

    private func ingest(_ telemetry: ScooterTelemetry) {
        guard let controller, controller.isConnected else { return }
        guard let updatedAt = telemetry.lastUpdate, Date().timeIntervalSince(updatedAt) < 10 else { return }
        guard tripRecorder?.isRecording != true else { finishOpen(); return }

        let now = Date()
        if let open, now.timeIntervalSince(open.endedAt) > sessionGap {
            finishOpen()
        }
        if let open, now.timeIntervalSince(open.endedAt) < sampleInterval {
            return
        }

        let sample = EnergySample(
            timestamp: now,
            batteryPct: telemetry.batteryPct,
            voltageV: telemetry.voltage,
            currentA: telemetry.currentA,
            tempC: telemetry.tempC,
            speedKmh: telemetry.speedKmh,
            gear: telemetry.gear
        )
        if open == nil {
            open = EnergySession(id: UUID(), startedAt: now, endedAt: now, samples: [sample])
        } else {
            open?.endedAt = now
            open?.samples.append(sample)
        }

        guard let session = open else { return }
        let due = lastPersistedAt.map { now.timeIntervalSince($0) >= persistInterval } ?? true
        if session.isWorthSaving, due {
            store.upsert(session)
            lastPersistedAt = now
        }
    }

    private func finishOpen() {
        guard let session = open else { return }
        open = nil
        lastPersistedAt = nil
        if session.isWorthSaving {
            store.upsert(session)
        } else {
            store.delete(id: session.id)
        }
    }
}
