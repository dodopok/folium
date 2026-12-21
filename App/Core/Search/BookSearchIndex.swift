import Foundation

/// Accent-insensitive search over title, author, author initials and ISBN.
struct BookSearchIndex {
    private var entries: [String: String] = [:]

    init(_ books: [Book] = []) {
        entries = Dictionary(
            books.map { ($0.id, Self.searchableText(for: $0)) }, uniquingKeysWith: { first, _ in first })
    }

    mutating func update(_ book: Book) { entries[book.id] = Self.searchableText(for: book) }
    mutating func remove(id: String) { entries[id] = nil }

    func search(_ query: String, in books: [Book]) -> [Book] {
        let normalized = query.normalized
        guard !normalized.isEmpty else { return [] }

        // "anglicanismo", "anglicano" and "anglicana" all mean the same shelf of this library.
        if normalized.hasPrefix("anglic") {
            return books.filter { $0.isAnglican || entries[$0.id]?.contains(" " + normalized) == true }
        }

        let terms = normalized.split(separator: " ").map(String.init)
        let hasLongTerm = terms.contains { $0.count > 2 }
        return books.filter { book in
            guard let text = entries[book.id] else { return false }
            return terms.allSatisfy { term in
                // Next to a longer word, "cs" is a set of initials and must match as a whole word.
                text.contains(term.count < 3 && hasLongTerm ? " \(term) " : term)
            }
        }
    }

    private static func searchableText(for book: Book) -> String {
        let initials = book.author.split(separator: ",").map { initialsVariants(of: String($0)) }
        let text = ([book.title, book.author] + initials + [book.isbn]).joined(separator: " ")
        return " \(text.normalized) "
    }

    /// "Clive Staples Lewis" → "C S Lewis CS Lewis".
    private static func initialsVariants(of name: String) -> String {
        let words = name.split { $0 == " " || $0 == "." }.map(String.init)
        guard let surname = words.last else { return "" }
        let initials = words.dropLast().compactMap { $0.first.map(String.init) }
        return "\(initials.joined(separator: " ")) \(surname) \(initials.joined()) \(surname)"
    }
}
