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

    @Test func `reads a Google Books search`() throws {
        let books = try #require(
            GoogleBooksResponse.books(
                from: Data(
                    """
                    {"items":[{"id":"abc","volumeInfo":{"title":"O Jardim","industryIdentifiers":[
                    {"type":"OTHER","identifier":"UOM:1"},{"type":"ISBN_10","identifier":"8535902775"}],
                    "imageLinks":{"thumbnail":"http://books.google.com/x?id=abc"}}},{"volumeInfo":{}}]}
                    """.utf8)))
        #expect(books.map(\.id) == ["google.abc"])
        #expect(books[0].isbn == ISBN("9788535902778"))
        #expect(books[0].coverURL?.absoluteString == "https://books.google.com/x?id=abc")
        #expect(GoogleBooksResponse.books(from: Data(#"{"totalItems":0}"#.utf8)) == [])
        #expect(GoogleBooksResponse.books(from: Data("<html>".utf8)) == nil)
    }

    @Test func `reads an Open Library search, preferring the edition`() throws {
        let books = try #require(
            OpenLibrarySearchResponse.books(
                from: Data(
                    """
                    {"docs":[{"key":"/works/1","title":"The Garden","author_name":["Lia Prado"],"first_publish_year":1950,
                    "cover_i":7,"editions":{"docs":[{"key":"/books/2","title":"O Jardim","isbn":["x","9788535902778"],
                    "publisher":["Maré"],"publish_date":"June 2004"}]}},
                    {"key":"/works/3","title":"Montanhas","first_publish_year":1960,"editions":{"docs":[]}}]}
                    """.utf8)))
        #expect(
            books[0].details == BookDetails(title: "O Jardim", author: "Lia Prado", publisher: "Maré", year: "2004"))
        #expect(books[0].isbn == ISBN("9788535902778"))
        #expect(books[0].coverURL?.absoluteString == "https://covers.openlibrary.org/b/id/7-L.jpg")
        #expect(books[1].details == BookDetails(title: "Montanhas", year: "1960"))
    }

    @Test func `reads BrasilAPI`() {
        let details = BrasilAPIResponse.details(
            from: Data(
                """
                {"isbn":"9788535902778","title":"O Jardim","subtitle":null,"authors":["Lia Prado"],"publisher":"Maré",
                "synopsis":"Um jardim.","year":2004,"page_count":210,"cover_url":null,"provider":"cbl"}
                """.utf8))
        #expect(
            details
                == BookDetails(
                    title: "O Jardim", author: "Lia Prado", publisher: "Maré", year: "2004", pages: "210",
                    summary: "Um jardim."))
        #expect(BrasilAPIResponse.details(from: Data(#"{"message":"ISBN não encontrado"}"#.utf8)) == nil)
    }

    @Test func `the closest books come first, each edition once`() {
        func book(_ id: String, _ title: String, author: String = "", isbn: String = "") -> OnlineBook {
            OnlineBook(id: id, details: BookDetails(title: title, author: author), isbn: ISBN(isbn))
        }
        let merged = OnlineBook.merged(
            [
                book("1", "Montanhas de Papel"), book("2", "O Jardim", isbn: "9788535902778"),
                book("3", "O Jardim das Marés", author: "Lia Prado"), book("4", "O jardim", isbn: "9788535902778"),
                book("5", "O Jardim das Mares", author: "Lia Prado"),
            ], for: "jardim mares prado")
        #expect(merged.map(\.id) == ["3"])
        #expect(OnlineBook.merged([book("2", "O Jardim")], for: "jard").map(\.id) == ["2"])
    }
}

/// These share the addresses of the real services, so they run one at a time.
@Suite(.serialized)
struct OnlineSearchTests {
    private func metadata(
        google: (Int, String) = (429, "{}"), openLibrary: (Int, String) = (500, ""),
        brasil: (Int, String) = (404, "{}"),
        googleKey: String = "", onGoogle: @escaping @Sendable (URLRequest) -> Void = { _ in }
    ) -> OnlineBookMetadata {
        _ = StubURLProtocol.session(host: "openlibrary.org") { _, _ in openLibrary }
        _ = StubURLProtocol.session(host: "brasilapi.com.br") { _, _ in brasil }
        let session = StubURLProtocol.session(host: "www.googleapis.com") { request, _ in
            onGoogle(request)
            return google
        }
        return OnlineBookMetadata(session: session, googleKey: googleKey)
    }

    private let openLibraryAnswer = #"{"docs":[{"key":"/works/1","title":"O Jardim das Marés"}]}"#

    @Test func `one source is enough`() async throws {
        let found = try await metadata(openLibrary: (200, openLibraryAnswer)).search("jardim das marés")
        #expect(found.map(\.id) == ["openlibrary./works/1"])
    }

    @Test func `no answer at all is a failure, not an empty list`() async {
        await #expect(throws: OnlineBookMetadata.Failure.self) { try await metadata().search("jardim") }
    }

    @Test func `the key goes to Google with the search`() async throws {
        let service = metadata(google: (200, "{}"), googleKey: "k1") { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            #expect(items.contains(URLQueryItem(name: "key", value: "k1")))
            #expect(items.contains(URLQueryItem(name: "q", value: "marés & praia")))
        }
        #expect(try await service.search("marés & praia").isEmpty)
    }

    @Test func `an ISBN that only the Brazilian agency knows is found`() async throws {
        let service = metadata(google: (200, "{}"), openLibrary: (200, "{}"), brasil: (200, #"{"title":"O Jardim"}"#))
        #expect(await service.details(for: try #require(ISBN("9788535902778")))?.title == "O Jardim")
    }
}
