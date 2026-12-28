/// Keeps nearby rows in a stable order. New scooters join the top group after
/// existing scooters; everything else is appended. Updates never reshuffle rows.
enum DiscoveryOrder {
    static func insertionIndex(isPriority: Bool, existingPriorities: [Bool]) -> Int {
        guard isPriority else { return existingPriorities.count }
        return existingPriorities.lastIndex(of: true).map { $0 + 1 } ?? 0
    }
}
