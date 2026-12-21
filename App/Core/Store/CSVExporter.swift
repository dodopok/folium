import Foundation

/// The library as a spreadsheet, so the family never depends on the app to keep its list.
struct CSVExporter {
    private static let header = [
        "titulo", "autor", "editora", "ano", "paginas", "isbn", "prateleira", "posicao", "raro", "nota",
    ]
    /// Makes Excel read the accents correctly.
    private static let byteOrderMark = "\u{FEFF}"

    static func export(books: [Book], comics: [Comic], layout: BookcaseLayout) -> String {
        let bookRows = books.map { row(for: $0, layout: layout) }
        let comicRows = comics.sorted { ($0.series, $0.number) < ($1.series, $1.number) }.map(row)
        let rows = [header] + bookRows + comicRows
        return byteOrderMark + rows.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    private static func row(for book: Book, layout: BookcaseLayout) -> [String] {
        let position = book.placement.flatMap { placement in
            layout[placement.shelf].spines.firstIndex { $0.bookID == book.id }
        }
        return [
            book.title, book.author, book.publisher, book.year, book.pages, book.isbn,
            book.placement?.shelf.rawValue ?? "", position.map { String($0 + 1) } ?? "",
            book.rarity?.summary ?? "", book.rarity?.note ?? "",
        ]
    }

    private static func row(for comic: Comic) -> [String] {
        var row = Array(repeating: "", count: header.count)
        row[0] = "\(comic.series) \(comic.number)"
        row[header.count - 1] = "gibi"
        return row
    }

    private static func escape(_ field: String) -> String {
        "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
}
