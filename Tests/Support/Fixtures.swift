import Foundation
import UIKit

@testable import Folium

extension Book {
    /// Short way to build books in tests, with predictable ids.
    static func sample(
        _ id: String, _ title: String = "", author: String = "", isbn: String = "", isAnglican: Bool = false,
        shelf: String? = nil, order: Double = 0, isLyingFlat: Bool = false, suggestedShelf: String? = nil
    ) -> Book {
        var book = Book(id: "book.\(id)", title: title.isEmpty ? "Livro \(id)" : title, author: author, artSeed: 7)
        book.isbn = isbn
        book.isAnglican = isAnglican
        book.placement = shelf.map { Placement(shelf: ShelfID($0), order: order, isLyingFlat: isLyingFlat) }
        book.suggestedPlacement = suggestedShelf.map { Placement(shelf: ShelfID($0), order: order) }
        return book
    }
}

/// Keeps snapshots in memory instead of writing files.
final class MemoryStorage: LibraryStorage, @unchecked Sendable {
    var saved: LibrarySnapshot?
    init(_ snapshot: LibrarySnapshot? = nil) { saved = snapshot }
    func load() -> LibrarySnapshot? { saved }
    func save(_ snapshot: LibrarySnapshot) { saved = snapshot }
}

/// Records what the store asks to send to iCloud.
@MainActor
final class SyncSpy: LibrarySyncing {
    private(set) var saves: [String] = []
    private(set) var deletions: [String] = []
    func enqueueSaves(_ recordIDs: [String]) { saves += recordIDs }
    func enqueueDeletions(_ recordIDs: [String]) { deletions += recordIDs }
}

enum TestSupport {
    static func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func profile(name: String = "Ana") -> UserProfile {
        let profile = UserProfile(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        profile.name = name
        return profile
    }

    @MainActor
    static func store(_ books: [Book] = [], comics: [Comic] = [], shelves: [ShelfRecord] = []) -> LibraryStore {
        LibraryStore(
            storage: MemoryStorage(LibrarySnapshot(books: books, comics: comics, shelves: shelves)),
            photos: PhotoStore(directory: temporaryDirectory()),
            profile: profile()
        )
    }

    static func image(_ color: UIColor = .red, size: CGSize = CGSize(width: 40, height: 60)) -> UIImage {
        UIImage.drawn(size: size, scale: 1, isOpaque: true) { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }
}
