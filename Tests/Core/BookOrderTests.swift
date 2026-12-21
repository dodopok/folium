import Foundation
import Testing

@testable import Folium

struct BookOrderTests {
    private let books: [Book] = {
        var books = [
            Book.sample("1", "Zelo", author: "Ana Lima", shelf: "B2", order: 1),
            Book.sample("2", "Árvore", author: "Bruno Alves", shelf: "B2", order: -1),
            Book.sample("3", "Mapa"),
        ]
        books[0].addedAt = Date(timeIntervalSince1970: 100)
        books[1].addedAt = Date(timeIntervalSince1970: 300)
        books[2].addedAt = Date(timeIntervalSince1970: 200)
        return books
    }()

    @Test(arguments: [
        (BookOrder.recent, ["2", "3", "1"]), (.author, ["2", "1", "3"]), (.title, ["2", "3", "1"]),
        (.shelf, ["2", "1", "3"]),
    ])
    func `sorts the covers`(order: BookOrder, expected: [String]) {
        let layout = BookcaseLayout(books: books, confirmedShelves: [ShelfID("B2")], comics: [])
        #expect(order.sorted(books, layout: layout).map(\.id) == expected.map { "book.\($0)" })
    }
}
