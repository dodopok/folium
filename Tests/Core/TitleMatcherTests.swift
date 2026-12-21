import Testing

@testable import Folium

struct TitleMatcherTests {
    private let matcher = TitleMatcher([
        .sample("1", "Teologia Sistemática: Uma Introdução aos Princípios Bíblicos", author: "Wayne Grudem"),
        .sample("2", "Teologia Sistemática", author: "Louis Berkhof"),
        .sample("3", "História Eclesiástica", author: "Eusébio de Cesareia"),
        .sample("4", "O Peregrino", author: "John Bunyan"),
    ])

    @Test func `matches a clean spine with certainty`() {
        let match = matcher.bestMatch(title: "O PEREGRINO", author: "BUNYAN")
        #expect(match?.book.id == "book.4")
        #expect(match?.confidence == .certain)
    }

    @Test func `tolerates reading mistakes`() {
        #expect(matcher.bestMatch(title: "HISTORIA ECLESIASTlCA")?.book.id == "book.3")
    }

    @Test func `the author breaks the tie between equal titles`() {
        #expect(matcher.bestMatch(title: "Teologia Sistemática", author: "Grudem")?.book.id == "book.1")
        #expect(matcher.bestMatch(title: "Teologia Sistemática", author: "Berkhof")?.book.id == "book.2")
    }

    @Test func `a different author lowers the confidence`() {
        let match = matcher.bestMatch(title: "O Peregrino", author: "Fernando Pessoa")
        #expect(match.map { $0.score < 1 } ?? true)
    }

    @Test func `unknown books do not match`() {
        #expect(matcher.bestMatch(title: "Culinária Italiana") == nil)
        #expect(matcher.bestMatch(title: "") == nil)
    }

    @Test func `a book is not used twice in the same photo`() {
        #expect(matcher.bestMatch(title: "O Peregrino", excluding: ["book.4"]) == nil)
    }

    @Test(arguments: [("casa", "casa", 0), ("casa", "caso", 1), ("", "abc", 3), ("livro", "livros", 1)])
    func `edit distance`(lhs: String, rhs: String, expected: Int) {
        #expect(TitleMatcher.editDistance(lhs, rhs) == expected)
    }

    @Test func `one word in common is not the same book`() {
        let matcher = TitleMatcher([.sample("1", "A Cozinha. Contos de Inverno", author: "Bruno Lima")])
        #expect(matcher.bestMatch(title: "Cozinha do Norte", author: "Ana Reis") == nil)
        // Without an author to tell them apart, the person is asked.
        #expect(matcher.bestMatch(title: "Cozinha do Norte")?.confidence == .doubtful)
        #expect(matcher.bestMatch(inText: "COZINHA DO NORTE Ana Reis") == nil)
        #expect(matcher.bestMatch(title: "A Cozinha")?.book.id == "book.1")
        #expect(matcher.bestMatch(inText: "A COZINHA BRUNO LIMA")?.confidence == .certain)
    }

    @Test func `similar short words are not taken for the same word`() {
        let matcher = TitleMatcher([.sample("1", "Canto da Morte", author: "Bruno Lima")])
        #expect(matcher.bestMatch(title: "Cozinha do Norte") == nil)
        #expect(TitleMatcher.likeness("norte", "morte") < TitleMatcher.likeness("eclesiastica", "eclesiastlca"))
        #expect(TitleMatcher.likeness("norte", "carta") == 0)
    }

    @Test func `a new book by an author is not the biography of that author`() {
        let matcher = TitleMatcher([.sample("1", "Ana Reis", author: "Bruno Lima")])
        #expect(matcher.bestMatch(inText: "RECEITAS PARA TODA HORA ANA REIS")?.confidence != .certain)
        #expect(matcher.bestMatch(inText: "ANA REIS BRUNO LIMA")?.confidence == .certain)
    }
}
