import Foundation

/// Which books stay lit on the bookcase while the others fade.
enum BookHighlight: Hashable {
    case tone(BookTone), rare, anglican, personal, author(String), search(String)

    var label: String {
        switch self {
        case .tone(let tone): tone.label
        case .rare: "Raros"
        case .anglican: "Anglicanos"
        case .personal: "Presentes"
        case .author(let name): name
        case .search(let query): query
        }
    }

    /// Fits a card: first names above, surname below.
    var shortLabel: String {
        guard case .author(let name) = self, let space = name.lastIndex(of: " ") else { return label }
        return name[..<space] + "\n" + name[name.index(after: space)...]
    }

    @MainActor
    func books(in library: LibraryStore) -> [Book] {
        switch self {
        case .tone(let tone): library.books.filter { BookAppearance($0).tone == tone }
        case .rare: library.rareBooks
        case .anglican: library.anglicanBooks
        case .personal: library.books.filter { $0.rarity?.isPersonal == true }
        case .author(let name): library.search(name)
        case .search(let query): library.search(query)
        }
    }
}
