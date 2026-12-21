import Foundation
import Testing

@testable import Folium

struct BookMetadataTests {
    @Test func `reads Google Books`() {
        let details = GoogleBooksResponse.details(
            from: Data(
                """
                {"items":[{"volumeInfo":{"title":"O Jardim","subtitle":"Das marés","authors":["Lia Prado","Caio Nunes"],
                "publishedDate":"1998-05","pageCount":0}}]}
                """.utf8))
        #expect(
            details == BookDetails(title: "O Jardim: Das marés", author: "Lia Prado, Caio Nunes", year: "1998"))
        #expect(GoogleBooksResponse.details(from: Data(#"{"totalItems":0}"#.utf8)) == nil)
    }

    @Test func `reads Open Library`() {
        let details = OpenLibraryResponse.details(
            from: Data(
                """
                {"ISBN:1":{"title":"O Jardim","authors":[{"name":"Lia Prado"}],"publishers":[{"name":"Maré"}],
                "publish_date":"June 2004","number_of_pages":210}}
                """.utf8))
        #expect(
            details
                == BookDetails(title: "O Jardim", author: "Lia Prado", publisher: "Maré", year: "2004", pages: "210"))
        #expect(OpenLibraryResponse.details(from: Data("{}".utf8)) == nil)
    }

    @Test func `the second source only completes the first`() {
        let completed = BookDetails(title: "A", year: "1998").completed(with: BookDetails(title: "B", author: "C"))
        #expect(completed == BookDetails(title: "A", author: "C", year: "1998"))
    }

    @Test func `filling gaps never replaces what the family wrote`() {
        var book = Book.sample("1", "Meu título")
        book.fillGaps(with: BookDetails(title: "Outro", author: "Autora"))
        #expect(book.title == "Meu título")
        #expect(book.author == "Autora")
    }
}
