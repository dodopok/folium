import XCTest
@testable import Folium

final class FoliumTests: XCTestCase {
    func testCSVKeepsCommasQuotesAndLineBreaksInsideFields() {
        let text = "title,creators,notes\r\n\"Bom, Mau e Feio\",\"Autor \"\"Apelido\"\" Silva\",\"linha 1\nlinha 2\"\nSimples,Fulano,\n"
        let rows = CSV.parse(text)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[1], ["Bom, Mau e Feio", "Autor \"Apelido\" Silva", "linha 1\nlinha 2"])
        XCTAssertEqual(rows[2], ["Simples", "Fulano", ""])
    }

    func testLibibPreviewMapsColumnsByName() {
        let csv = """
        item_type,title,creators,ean_isbn13,upc_isbn10,publisher,publish_date,tags,length
        book,Cristianismo Puro e Simples,C. S. Lewis,9788578601591,,Martins Fontes,2009-05-01,"teologia, classicos",280
        book,Sem Isbn,Alguém,,,,,,
        book,,Sem título,,,,,,
        """
        let preview = LibibImporter.preview(csv: csv)
        XCTAssertEqual(preview.rows.count, 2)
        XCTAssertEqual(preview.rows[0].author, "C. S. Lewis")
        XCTAssertEqual(preview.rows[0].isbn, "9788578601591")
        XCTAssertEqual(preview.rows[0].year, "2009")
        XCTAssertEqual(preview.rows[0].pages, 280)
        XCTAssertEqual(preview.withoutISBN, 1)
        XCTAssertEqual(preview.withoutPublisher, 1)
    }

    func testISBNChecksums() {
        XCTAssertTrue(ISBN.isValid("978-85-7860-159-1"))
        XCTAssertFalse(ISBN.isValid("9788578601592"))
        XCTAssertTrue(ISBN.isValid("0-306-40615-2"))
        XCTAssertTrue(ISBN.isValid("080442957X"))
        XCTAssertFalse(ISBN.isValid("12345"))
    }

    func testPublishersWithDifferentSpellingsAreGrouped() {
        let groups = Publishers.groups(["Vida Nova", "VIDA NOVA", "Vida Nova", "Mundo Cristão", "Editora Mundo Cristao", "Ultimato"])
        XCTAssertEqual(groups.count, 2)
        let vida = groups.first { $0.key == "vida nova" }
        XCTAssertEqual(vida?.canonical, "Vida Nova")
        XCTAssertEqual(vida?.total, 3)
        let mundo = groups.first { $0.key == "mundo cristao" }
        XCTAssertEqual(mundo?.canonical, "Mundo Cristão")
    }

    func testMatcherFindsTitleIgnoringAccentsAndCase() {
        let query = Set(TextTools.tokens("CRISTIANISMO PURO E SIMPLES c s lewis"))
        let good = Matcher.score(queryTokens: query, title: "Cristianismo Puro e Simples", author: "C. S. Lewis")
        let bad = Matcher.score(queryTokens: query, title: "A Abolição do Homem", author: "C. S. Lewis")
        XCTAssertGreaterThanOrEqual(good, 1.0)
        XCTAssertLessThan(bad, 0.34)
    }

    func testShelfLettersAndNames() {
        XCTAssertEqual(Shelving.letter(0), "A")
        XCTAssertEqual(Shelving.letter(3), "D")
        XCTAssertEqual(Shelving.shelfName(0), "Topo")
        XCTAssertEqual(ShelfRef(module: 1, shelf: 3).label, "Estante B · Prateleira 3")
    }

    func testStableHashDoesNotChangeBetweenRuns() {
        XCTAssertEqual(StableHash.of("folium"), StableHash.of("folium"))
        XCTAssertEqual(StableHash.of(""), 0xcbf29ce484222325)
    }

    func testClaudeRequestBodyAndResponseHandling() throws {
        let body = ClaudeClient.body(text: "oi", images: [Data([1, 2, 3])], schema: ["type": "object"], maxTokens: 100)
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-5")
        let messages = body["messages"] as? [[String: Any]]
        let content = messages?.first?["content"] as? [[String: Any]]
        XCTAssertEqual(content?.count, 2)
        XCTAssertEqual(content?.first?["type"] as? String, "image")
        XCTAssertNotNil(body["output_config"])

        let ok = Data(#"{"stop_reason":"end_turn","content":[{"type":"thinking","thinking":""},{"type":"text","text":"olá"}]}"#.utf8)
        XCTAssertEqual(try ClaudeClient.text(from: ok, status: 200), "olá")

        let refused = Data(#"{"stop_reason":"refusal","content":[]}"#.utf8)
        XCTAssertThrowsError(try ClaudeClient.text(from: refused, status: 200))

        let denied = Data(#"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#.utf8)
        XCTAssertThrowsError(try ClaudeClient.text(from: denied, status: 401))
    }
}
