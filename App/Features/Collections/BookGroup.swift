import Foundation

/// A set of books that can be opened as a grid.
enum BookGroup: Hashable {
    case author(String)
    case anglican
    /// Anglican books without an ISBN: likely old editions, worth checking for rarities.
    case anglicanWithoutISBN
    case collection(id: String)

    @MainActor
    func name(in library: LibraryStore) -> String {
        switch self {
        case .author(let name): name
        case .anglican: "Anglicanismo"
        case .anglicanWithoutISBN: "Anglicanos sem ISBN"
        case .collection(let id): library.collection(id)?.name ?? "Coleção"
        }
    }

    @MainActor
    func books(in library: LibraryStore) -> [Book] {
        switch self {
        // The same books the search finds, so the count is the same everywhere.
        case .author(let name): library.search(name)
        case .anglican: library.anglicanBooks
        case .anglicanWithoutISBN: library.anglicanBooks.filter { $0.isbn.isEmpty && !$0.isRare }
        case .collection(let id): library.collection(id)?.bookIDs.compactMap(library.book) ?? []
        }
    }
}

extension [Book] {
    /// Real covers first, keeping the order inside each half.
    var coversFirst: [Book] { filter(\.hasCover) + filter { !$0.hasCover } }
}
