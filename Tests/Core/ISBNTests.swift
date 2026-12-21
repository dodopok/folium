import Testing

@testable import Folium

struct ISBNTests {
    @Test(arguments: ["9780306406157", "978-0-306-40615-7", "0306406152", "0-306-40615-2"])
    func `accepts both formats and keeps the 13-digit form`(text: String) {
        #expect(ISBN(text)?.value == "9780306406157")
    }

    @Test func `accepts the X check digit`() {
        #expect(ISBN("0-8044-2957-X")?.value == "9780804429573")
    }

    @Test(arguments: ["9780306406158", "0306406153", "7891234567895", "12345", "", "X306406152"])
    func `rejects wrong check digits and other barcodes`(text: String) {
        #expect(ISBN(text) == nil)
    }

    @Test func `finds the code inside a back cover`() {
        let text = "Editora Exemplo 2016\nISBN 978-0-306-40615-7\nwww.exemplo.com.br"
        #expect(ISBN.first(in: text)?.value == "9780306406157")
        #expect(ISBN.first(in: "Tel. 11 5555-0100") == nil)
    }
}
