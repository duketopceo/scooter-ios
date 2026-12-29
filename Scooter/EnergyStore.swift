import Foundation

/// Persists automatic connected sessions (charging, idle, or untracked discharge).
/// Rides stay in TripStore so there is one source of truth per recorded ride.
final class EnergyStore: ObservableObject {
    @Published private(set) var sessions: [EnergySession] = []

    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = base.appendingPathComponent("Scooter", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.fileURL = dir.appendingPathComponent("energy-sessions.json")
        }
        load()
    }

    func upsert(_ session: EnergySession) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index] = session
        } else {
            sessions.append(session)
        }
        sessions.sort { $0.startedAt > $1.startedAt }
        save()
    }

    func delete(id: UUID) {
        sessions.removeAll { $0.id == id }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        sessions = (try? JSONDecoder().decode([EnergySession].self, from: data)) ?? []
        sessions.sort { $0.startedAt > $1.startedAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
