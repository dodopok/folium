import Foundation

/// Everything that is stored on disk and mirrored to iCloud.
protocol SyncedRecord: Codable, Identifiable, Hashable where ID == String {
    static var kind: RecordKind { get }
    var id: String { get }
    var updatedAt: Date { get set }
}

enum RecordKind: String, Codable, CaseIterable {
    case library, book, comic, shelf, collection, activity, photo

    /// Record ids start with their kind: "book.libib-0001", "photo.<uuid>".
    init?(recordID: String) {
        guard let prefix = recordID.split(separator: ".").first else { return nil }
        self.init(rawValue: String(prefix))
    }

    func makeID(_ suffix: String = UUID().uuidString) -> String { "\(rawValue).\(suffix)" }
}
