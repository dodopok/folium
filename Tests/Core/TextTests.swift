import Testing

@testable import Folium

struct TextTests {
    @Test func `normalizing ignores accents, case and punctuation`() {
        #expect("  Ação & Oração: Fé!".normalized == "acao oracao fe")
    }

    @Test func `counted picks singular and plural`() {
        #expect(counted(1, "livro", "livros") == "1 livro")
        #expect(counted(0, "livro", "livros") == "0 livros")
    }
}

struct BookTitleTests {
    @Test(arguments: [
        ("Em Defesa de Cristo: Um Jornalista Investiga", "Em Defesa de Cristo"),
        ("A Trindade, as Escrituras. Contribuições", "A Trindade, as Escrituras"),
        ("Livro As Crônicas", "As Crônicas"),
        ("1984", "1984"),
    ])
    func `drops the subtitle`(title: String, expected: String) {
        #expect(BookTitle.short(title) == expected)
    }

    @Test(arguments: [
        ("ANA LIMA - MARÉS- (PORTUGUESE) - BRAZIL", "Ana Lima", "MARÉS"),
        ("Ana Lima: Uma Biografia", "Ana Lima", "Ana Lima"),
        ("Ana Lima", "Ana Lima", "Ana Lima"),
        ("Marés - Contos", "Ana Lima", "Marés"),
        ("Marés", "", "Marés"),
    ])
    func `the author is not the title`(title: String, author: String, expected: String) {
        #expect(BookTitle.short(title, author: author) == expected)
    }

    @Test func `a long title fits a list without cutting words`() {
        #expect(BookTitle.compact("O Peregrino: Uma Viagem") == "O Peregrino: Uma Viagem")
        #expect(BookTitle.compact("O Jardim das Marés: Um Estudo Longo", limit: 20) == "O Jardim das Marés")
        #expect(BookTitle.compact("O Jardim das Marés e dos Ventos", limit: 22) == "O Jardim das Marés…")
        #expect(BookTitle.compact("Otorrinolaringologia", limit: 5) == "Otorrinolaringologia")
    }

    @Test func `never leaves a dangling word`() {
        #expect(BookTitle.droppingLastWord("História da Igreja na Inglaterra") == "História da Igreja")
        #expect(BookTitle.droppingLastWord("Bíblia") == "Bíblia")
    }
}

struct ShelfIDTests {
    @Test func `splits module and level`() {
        #expect(ShelfID("C4").module == "C")
        #expect(ShelfID("C4").level == 4)
        #expect(ShelfID("C4").moduleIndex == 2)
        #expect(ShelfID("C0").isTop)
    }

    @Test func `the bookcase has twenty shelves`() {
        #expect(Bookcase.shelves.count == 20)
        #expect(Bookcase.shelves.first == ShelfID("A1"))
        #expect(Bookcase.shelves.last == ShelfID("D5"))
    }
}
