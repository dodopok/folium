import Foundation

/// The Libib catalogue that ships with the app, used only the first time the library is created.
struct SeedLibrary {
    var name = LibraryInfo.defaultName
    var books: [Book] = []
    var confirmedShelves: [ShelfID] = []

    static let bundled: SeedLibrary = {
        guard
            let url = Bundle.main.url(forResource: "seed", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let seed = try? SeedLibrary(json: data)
        else { return SeedLibrary() }
        return seed
    }()

    init() {}

    init(json: Data) throws {
        let file = try JSONDecoder().decode(SeedFile.self, from: json)
        name = file.libraryName
        confirmedShelves = file.confirmedShelves
        books = file.books.map { $0.book(confirmedShelves: Set(file.confirmedShelves)) }
    }

    var snapshot: LibrarySnapshot {
        LibrarySnapshot(
            info: LibraryInfo(updatedAt: .distantPastForSeed, name: name),
            books: books,
            shelves: confirmedShelves.map { shelf in
                var record = ShelfRecord(shelf, confirmedAt: Date())
                record.updatedAt = .distantPastForSeed
                return record
            }
        )
    }
}

private struct SeedFile: Decodable {
    var libraryName: String
    var confirmedShelves: [ShelfID]
    var books: [Entry]

    struct Entry: Decodable {
        var row: Int
        var title: String
        var author, publisher, year, pages, isbn, summary, addedOn: String?
        var shelf: ShelfID?
        var order: Double?
        var isAnglican, hasCover: Bool?
        var spineColors: [String]?

        func book(confirmedShelves: Set<ShelfID>) -> Book {
            let placement = shelf.map { Placement(shelf: $0, order: order ?? 0) }
            let isConfirmed = shelf.map(confirmedShelves.contains) ?? false
            return Book(
                // Both phones must agree on the ids, so they come from the catalogue row.
                id: Book.kind.makeID(String(format: "libib-%04d", row)),
                updatedAt: .distantPastForSeed,
                title: title,
                author: author ?? "",
                publisher: publisher ?? "",
                year: year ?? "",
                pages: pages ?? "",
                isbn: isbn ?? "",
                summary: summary ?? "",
                isAnglican: isAnglican ?? false,
                addedAt: addedOn.flatMap(Self.dayFormatter.date) ?? .distantPastForSeed,
                artSeed: row,
                bundledCover: hasCover == true ? row : nil,
                spineColors: spineColors,
                placement: isConfirmed ? placement : nil,
                suggestedPlacement: placement
            )
        }

        private static let dayFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter
        }()
    }
}

extension Date {
    /// Older than any edit, so a real change on either phone always wins over the seed.
    fileprivate static let distantPastForSeed = Date(timeIntervalSince1970: 0)
}
