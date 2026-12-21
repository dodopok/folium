import Foundation

/// Ways to sort the grid of covers.
enum BookOrder: String, CaseIterable, Identifiable {
    case recent, author, title, shelf

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recent: "Recentes"
        case .author: "Autor"
        case .title: "Título"
        case .shelf: "Prateleira"
        }
    }

    func sorted(_ books: [Book], layout: BookcaseLayout) -> [Book] {
        switch self {
        case .recent:
            // Books added on the same day keep the order in which they entered.
            return books.enumerated()
                .sorted { ($0.element.addedAt, $1.offset) > ($1.element.addedAt, $0.offset) }
                .map(\.element)
        case .author: return sorted(books) { [Self.surname($0), $0.title.normalized] }
        case .title: return sorted(books) { [$0.title.normalized] }
        case .shelf: return sorted(books) { Self.shelfKey($0, layout: layout) }
        }
    }

    /// Computes each key only once, which matters because normalizing text is slow.
    private func sorted(_ books: [Book], by key: (Book) -> [String]) -> [Book] {
        books.map { (key: key($0), book: $0) }
            .sorted { $0.key.lexicographicallyPrecedes($1.key) }
            .map(\.book)
    }

    private static func surname(_ book: Book) -> String {
        // Books without an author go to the end.
        book.mainAuthor.split(separator: " ").last.map { String($0).normalized } ?? "\u{FFFF}"
    }

    /// Confirmed books in their real order, then the provisional ones.
    private static func shelfKey(_ book: Book, layout: BookcaseLayout) -> [String] {
        guard let placement = book.placement else {
            return ["1", layout.shelf(of: book.id).rawValue, book.title.normalized]
        }
        let order = String(format: "%010.3f", placement.order + 1000)
        return ["0", placement.shelf.rawValue, placement.isLyingFlat ? "1" : "0", order]
    }
}
