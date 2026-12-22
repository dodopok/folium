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

    @Test func `finds a book whose catalogue title starts with the author`() {
        let matcher = TitleMatcher([.sample("1", "ANA LIMA - MARÉS ALTAS- (PORTUGUESE) - BRAZIL", author: "ANA LIMA")])
        #expect(matcher.bestMatch(title: "Marés Altas", author: "Ana Lima")?.confidence == .certain)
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

    @Test func `volumes of a series are told apart by the subtitle`() {
        let matcher = TitleMatcher([
            .sample("1", "Crônicas do Porto: Invernos", author: "Bruno Lima"),
            .sample("2", "Crônicas do Porto: Verões", author: "Bruno Lima"),
        ])
        #expect(matcher.bestMatch(inText: "LIMA CRONICAS DO PORTO VEROES")?.book.id == "book.2")
        #expect(matcher.bestMatch(inText: "LIMA CRONICAS DO PORTO INVERNOS")?.book.id == "book.1")
        // Without the subtitle it can be any of them, so the person is asked.
        #expect(matcher.bestMatch(title: "Crônicas do Porto", author: "Lima")?.confidence == .doubtful)
    }

    @Test func `a publisher or a loose word is not a book`() {
        let matcher = TitleMatcher([.sample("1", "Pão da Vida - Leituras", author: "Ana Reis")])
        #expect(matcher.bestMatch(title: "Vida") == nil)
        #expect(matcher.bestMatch(inText: "VIDA") == nil)
    }

    @Test func `the same title by someone else needs a yes`() {
        #expect(matcher.bestMatch(title: "O Peregrino", author: "Fernando Pessoa")?.confidence != .certain)
        // A first name in common is not the same author.
        #expect(matcher.bestMatch(title: "O Peregrino", author: "John Moura")?.confidence != .certain)
    }

    @Test func `another piece of a book already found does not become a second book`() {
        let matcher = TitleMatcher([
            .sample("1", "História das Ferrovias", author: "Caio Nunes"),
            .sample("2", "História das Pontes", author: "Caio Nunes"),
        ])
        #expect(matcher.bestMatch(title: "História das Ferrovias", excluding: ["book.1"]) == nil)
    }

    @Test func `notes of the catalogue do not get in the way`() {
        let matcher = TitleMatcher([.sample("1", "Anjo (Em Portugues do Brasil)", author: "Ana Reis")])
        #expect(matcher.bestMatch(title: "Anjo", author: "Ana Reis")?.confidence == .certain)
    }

    @Test func `labels of volumes and boxes do not hide the title`() {
        let matcher = TitleMatcher([
            .sample("1", "Coleção Torre de Areia - 7 Volumes (Em Portugues do Brasil)", author: "Ana Reis"),
            .sample("2", "Torre de Areia e o Último Inverno", author: "Ana Reis"),
            .sample("3", "O Barco Perdido - Livro Um (1) - Marés", author: "Bruno Lima"),
        ])
        let box = matcher.bestMatch(title: "Torre de Areia: Série Completa", author: "Ana Reis")
        #expect(box?.book.id == "book.1")
        #expect(box?.confidence == .certain)
        let volume = matcher.bestMatch(title: "Livro Um: O Barco Perdido", author: "Bruno Lima")
        #expect(volume?.book.id == "book.3")
        #expect(volume?.confidence == .certain)
        #expect(matcher.bestMatch(title: "Livro Dois: A Ilha de Sal", author: "Bruno Lima") == nil)
    }

    @Test func `a title cut in the middle of a word becomes a suggestion`() {
        let matcher = TitleMatcher([
            .sample("1", "O Filho de Netuno", author: "Bruno Lima"),
            .sample("2", "O Barco Perdido", author: "Bruno Lima"),
        ])
        let match = matcher.bestMatch(title: "Livro Dois: O Filho de Ne", author: "Bruno Lima")
        #expect(match?.book.id == "book.1")
        #expect(match?.confidence == .doubtful)
        #expect(matcher.bestMatch(title: "O Barco Perdi", author: "Bruno Lima")?.book.id == "book.2")
        // Without the author, half a word says too little.
        #expect(matcher.bestMatch(title: "O Filho de Ne") == nil)
        #expect(matcher.bestMatch(title: "O Filho do Mar", author: "Bruno Lima")?.confidence != .certain)
    }

    @Test func `a new book by an author is not the biography of that author`() {
        let matcher = TitleMatcher([.sample("1", "Ana Reis", author: "Bruno Lima")])
        #expect(matcher.bestMatch(inText: "RECEITAS PARA TODA HORA ANA REIS")?.confidence != .certain)
        #expect(matcher.bestMatch(inText: "ANA REIS BRUNO LIMA")?.confidence == .certain)
    }
}
