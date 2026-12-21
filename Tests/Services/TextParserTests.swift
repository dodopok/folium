import CoreGraphics
import Testing

@testable import Folium

private func line(_ text: String, height: CGFloat = 0.05) -> TextLine {
    TextLine(text: text, box: CGRect(x: 0.1, y: 0.1, width: 0.5, height: height), confidence: 1)
}

struct ComicTextParserTests {
    @Test func `reads the series and a labelled number`() {
        let comic = ComicTextParser.comic(from: [
            line("TURMA DA MÔNICA"), line("JOVEM"), line("Nº 37"), line("R$ 7,50"),
        ])
        #expect(comic?.series == MonicaJovem.series)
        #expect(comic?.number == 37)
        #expect(comic?.confidence == .high)
    }

    @Test func `a loose number is only a guess`() {
        let comic = ComicTextParser.comic(from: [line("Turma da Mônica Jovem"), line("12")])
        #expect(comic?.number == 12)
        #expect(comic?.confidence == .medium)
    }

    @Test func `several loose numbers become alternatives, the largest letters first`() {
        let comic = ComicTextParser.comic(from: [
            line("Turma da Mônica Jovem"), line("8", height: 0.02), line("71", height: 0.06),
        ])
        #expect(comic?.number == 71)
        #expect(comic?.alternatives == [8])
        #expect(comic?.confidence == .low)
    }

    @Test func `ignores numbers outside the series`() {
        let comic = ComicTextParser.comic(from: [line("Turma da Mônica Jovem"), line("500")])
        #expect(comic?.number == nil)
    }

    @Test func `nothing readable is no comic`() { #expect(ComicTextParser.comic(from: []) == nil) }
}

struct CoverTextParserTests {
    @Test func `the largest letters are the title`() {
        let book = CoverTextParser.book(from: [
            line("O JARDIM", height: 0.1), line("DAS MARÉS", height: 0.09), line("Lia Prado", height: 0.03),
        ])
        #expect(book?.title == "O Jardim das Marés")
        #expect(book?.transcript.contains("Lia Prado") == true)
        #expect(book?.confidence == .low)
    }

    @Test func `a cover without letters is not a book`() {
        #expect(CoverTextParser.book(from: [line("123")]) == nil)
    }
}
