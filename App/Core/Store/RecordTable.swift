import Foundation

/// Ordered records with constant-time lookup by id.
struct RecordTable<Record: SyncedRecord> {
    private(set) var all: [Record] = []
    private var positions: [String: Int] = [:]

    init(_ records: [Record] = []) {
        for record in records { upsert(record) }
    }

    subscript(id: String) -> Record? { positions[id].map { all[$0] } }

    mutating func upsert(_ record: Record) {
        if let position = positions[record.id] {
            all[position] = record
        } else {
            positions[record.id] = all.count
            all.append(record)
        }
    }

    /// Accepts a record from the other phone unless the local one is more recent.
    mutating func merge(_ record: Record) {
        if let local = self[record.id], local.updatedAt > record.updatedAt { return }
        upsert(record)
    }

    mutating func remove(_ ids: Set<String>) {
        guard ids.contains(where: { positions[$0] != nil }) else { return }
        self = RecordTable(all.filter { !ids.contains($0.id) })
    }
}
