import Foundation

/// A shelf that someone has already photographed or filled by hand.
struct ShelfRecord: SyncedRecord {
    static let kind = RecordKind.shelf

    var id: String
    var updatedAt = Date()
    var shelf: ShelfID
    var confirmedAt: Date?
    var photoID: String?

    init(_ shelf: ShelfID, confirmedAt: Date? = nil) {
        id = Self.kind.makeID(shelf.rawValue)
        self.shelf = shelf
        self.confirmedAt = confirmedAt
    }

    var isConfirmed: Bool { confirmedAt != nil }
}

struct BookCollection: SyncedRecord {
    static let kind = RecordKind.collection

    var id = kind.makeID()
    var updatedAt = Date()
    var name: String
    var bookIDs: [String] = []

    func contains(_ book: Book) -> Bool { bookIDs.contains(book.id) }

    mutating func toggle(_ book: Book) {
        if contains(book) { bookIDs.removeAll { $0 == book.id } } else { bookIDs.append(book.id) }
    }
}

struct Activity: SyncedRecord {
    static let kind = RecordKind.activity

    var id = kind.makeID()
    var updatedAt = Date()
    var personID: String
    var personName: String
    /// Sentence without the subject: "guardou Anglican Identities na D4".
    var predicate: String
}

struct LibraryInfo: SyncedRecord {
    static let kind = RecordKind.library
    static let defaultName = "Nossa biblioteca"

    var id = kind.rawValue
    var updatedAt = Date()
    var name = defaultName
}

/// The whole library as it is written to disk.
struct LibrarySnapshot: Codable, Equatable {
    var info = LibraryInfo()
    var books: [Book] = []
    var comics: [Comic] = []
    var shelves: [ShelfRecord] = []
    var collections: [BookCollection] = []
    var activities: [Activity] = []
}
