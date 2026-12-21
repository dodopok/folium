import Testing

@testable import Folium

struct BookSearchIndexTests {
    private let books = [
        Book.sample("1", "Cristianismo Puro e Simples", author: "Clive Staples Lewis", isbn: "9788500000003"),
        Book.sample("2", "Ortodoxia", author: "Gilbert Keith Chesterton"),
        Book.sample("3", "Oração Comum", isAnglican: true),
        Book.sample("4", "Física Básica", author: "Ana Lima"),
    ]

    private func titles(_ query: String) -> [String] {
        BookSearchIndex(books).search(query, in: books).map(\.title)
    }

    @Test func `ignores accents`() { #expect(titles("oracao") == ["Oração Comum"]) }

    @Test(arguments: ["cs lewis", "c s lewis", "C.S. Lewis", "lewis cristianismo"])
    func `finds authors by initials and any word order`(query: String) {
        #expect(titles(query) == ["Cristianismo Puro e Simples"])
    }

    @Test func `initials match only whole words`() {
        // "si" is part of "Simples" and "Física", but next to a long word it means initials.
        #expect(titles("si lewis").isEmpty)
    }

    @Test func `any form of anglican brings the anglican books`() {
        #expect(titles("Anglicanismo") == ["Oração Comum"])
        #expect(titles("anglicana") == ["Oração Comum"])
    }

    @Test func `finds by ISBN`() { #expect(titles("9788500000003") == ["Cristianismo Puro e Simples"]) }

    @Test func `an empty query finds nothing`() { #expect(titles("  ").isEmpty) }

    @Test func `follows edits and removals`() {
        var index = BookSearchIndex(books)
        var edited = books[1]
        edited.title = "Hereges"
        index.update(edited)
        #expect(index.search("hereges", in: [edited]).count == 1)
        index.remove(id: edited.id)
        #expect(index.search("hereges", in: [edited]).isEmpty)
    }
}
