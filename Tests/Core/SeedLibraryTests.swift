import Foundation
import Testing

@testable import Folium

struct SeedLibraryTests {
    private let json = Data(
        """
        {"libraryName": "Biblioteca Teste", "confirmedShelves": ["B4"], "books": [
          {"row": 0, "title": "Primeiro", "author": "Ana Lima", "isbn": "9780306406157", "shelf": "B4", "order": 2,
           "addedOn": "2023-07-24", "spineColors": ["112233", "FFFFFF", "445566"], "hasCover": true},
          {"row": 1, "title": "Segundo", "shelf": "C1", "order": 5, "isAnglican": true},
          {"row": 2, "title": "Terceiro"}
        ]}
        """.utf8)

    @Test func `imports the catalogue`() throws {
        let seed = try SeedLibrary(json: json)
        #expect(seed.name == "Biblioteca Teste")
        #expect(seed.books.map(\.id) == ["book.libib-0000", "book.libib-0001", "book.libib-0002"])
        #expect(seed.books[0].bundledCover == 0)
        #expect(seed.books[0].addedAt > Date(timeIntervalSince1970: 1_690_000_000))
        #expect(seed.books[1].isAnglican)
        #expect(seed.books[1].bundledCover == nil)
    }

    @Test func `only photographed shelves give a confirmed spot`() throws {
        let books = try SeedLibrary(json: json).books
        #expect(books[0].placement == Placement(shelf: ShelfID("B4"), order: 2))
        #expect(books[1].placement == nil)
        #expect(books[1].suggestedPlacement?.shelf == ShelfID("C1"))
        #expect(books[2].suggestedPlacement == nil)
    }

    @Test func `starts without inventing rarities, comics or activity`() throws {
        let snapshot = try SeedLibrary(json: json).snapshot
        #expect(snapshot.books.allSatisfy { !$0.isRare })
        #expect(snapshot.comics.isEmpty)
        #expect(snapshot.activities.isEmpty)
    }
}
