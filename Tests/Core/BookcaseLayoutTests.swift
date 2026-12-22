import CoreGraphics
import Testing

@testable import Folium

struct BookcaseLayoutTests {
    private func books(_ count: Int, shelf: String? = nil, suggested: String? = nil) -> [Book] {
        (0..<count).map {
            var book = Book.sample("\($0)", shelf: shelf, order: Double($0), suggestedShelf: suggested)
            book.artSeed = $0
            return book
        }
    }

    @Test(arguments: [1, 5, 27, 60])
    func `spines never overflow the shelf nor overlap`(count: Int) {
        let layout = BookcaseLayout(books: books(count, suggested: "D1"), confirmedShelves: [], comics: [])
        let spines = layout[ShelfID("D1")].spines
        #expect(spines.count == count)
        #expect(spines.allSatisfy { $0.x >= 0 && $0.x + $0.width <= BookcaseLayout.shelfWidth })
        #expect(spines.allSatisfy { $0.height < BookcaseLayout.shelfHeight })
        for (left, right) in zip(spines, spines.dropFirst()) { #expect(left.x + left.width <= right.x + 0.01) }
    }

    @Test func `keeps the confirmed order`() {
        let shuffled = books(8, shelf: "C2").shuffled()
        let layout = BookcaseLayout(books: shuffled, confirmedShelves: [ShelfID("C2")], comics: [])
        #expect(layout[ShelfID("C2")].spines.map(\.bookID) == (0..<8).map { "book.\($0)" })
        #expect(layout[ShelfID("C2")].isConfirmed)
    }

    @Test func `provisional books leave a shelf once it is confirmed`() {
        let layout = BookcaseLayout(
            books: books(6, suggested: "C2"), confirmedShelves: [ShelfID("C2")], comics: [])
        #expect(layout[ShelfID("C2")].isEmpty)
        #expect(layout.piles.joined().count == 6)
        #expect(layout.shelf(of: "book.0").isTop)
    }

    @Test func `every book is drawn exactly once`() {
        let all =
            books(30, suggested: "A2") + [.sample("x"), .sample("y", shelf: "A0"), .sample("z", shelf: "B5")]
        let layout = BookcaseLayout(books: all, confirmedShelves: [], comics: [])
        let drawn = layout.shelves.values.flatMap { $0.spines.map(\.bookID) + $0.flatBookIDs } + layout.piles.joined()
        #expect(drawn.sorted() == all.map(\.id).sorted())
    }

    @Test func `flat books stay out of the row`() {
        let flat = Book.sample("flat", shelf: "B4", order: 9, isLyingFlat: true)
        let layout = BookcaseLayout(
            books: books(3, shelf: "B4") + [flat], confirmedShelves: [ShelfID("B4")], comics: [])
        #expect(layout[ShelfID("B4")].flatBookIDs == ["book.flat"])
        #expect(layout.positionDescription(of: "book.flat") == "Deitado, à direita")
    }

    @Test func `describes the position from the closest side`() {
        let layout = BookcaseLayout(
            books: books(10, shelf: "C2"), confirmedShelves: [ShelfID("C2")], comics: [])
        #expect(layout.positionDescription(of: "book.0") == "1º da esquerda para a direita")
        #expect(layout.positionDescription(of: "book.9") == "1º da direita para a esquerda")
    }

    @Test func `measured books keep their proportions`() {
        var thin = Book.sample("thin", shelf: "C2", order: 0)
        var thick = Book.sample("thick", shelf: "C2", order: 1)
        thin.measuredThickness = 0.03
        thick.measuredThickness = 0.09
        let layout = BookcaseLayout(books: [thin, thick], confirmedShelves: [ShelfID("C2")], comics: [])
        let widths = layout[ShelfID("C2")].spines.map(\.width)
        #expect(widths[1] > widths[0] * 2)
    }

    @Test func `real spines are not inflated to fill the shelf`() {
        var spine = Book.sample("spine", shelf: "C2", order: 0)
        var box = Book.sample("box", shelf: "C2", order: 1)
        spine.measuredProportion = 0.1
        box.measuredProportion = 0.7
        let layout = BookcaseLayout(books: [spine, box], confirmedShelves: [ShelfID("C2")], comics: [])
        let spines = layout[ShelfID("C2")].spines
        #expect(spines[0].width <= spines[0].height * 0.1 * 1.2)
        #expect(spines[1].width > 70)
    }

    @Test func `comics have their own shelves`() {
        let comics = [Comic(series: MonicaJovem.series, number: 3), Comic(series: "Cebolinha", number: 10)]
        let layout = BookcaseLayout(books: [], confirmedShelves: [], comics: comics)
        #expect(layout[Bookcase.monicaJovemShelf].monicaJovemIssues == [3])
        #expect(layout[Bookcase.classicComicsShelf].classicComicCount == 1)
    }
}

struct StableHashTests {
    @Test func `gives the same number on every launch`() {
        #expect(stableHash(0, salt: 1) == stableHash(0, salt: 1))
        #expect(stableHash(12, salt: 3) != stableHash(13, salt: 3))
        #expect((0..<500).allSatisfy { stableHash($0, salt: 9) >= 0 })
    }
}
