import Testing
import UIKit

@testable import Folium

struct ShelfScanTests {
    private let library = [
        Book.sample("1", "O Jardim das Marés", author: "Lia Prado"),
        .sample("2", "História das Ferrovias", author: "Caio Nunes"),
        .sample("3", "Montanhas de Papel", author: "Davi Moura"),
    ]

    private func spine(_ title: String, x: CGFloat, alternatives: [RecognizedSpine] = []) -> RecognizedSpine {
        RecognizedSpine(
            box: CGRect(x: x, y: 0.1, width: 0.1, height: 0.8), title: title, alternatives: alternatives)
    }

    private func scan(_ spines: [RecognizedSpine]) -> ShelfScan {
        ShelfScan(
            shelf: ShelfID("B4"), photo: TestSupport.image(size: CGSize(width: 200, height: 100)), spines: spines,
            library: library)
    }

    @Test func `matches each spine and leaves strangers to review`() {
        let scan = scan([spine("Historia das Ferrovias", x: 0), spine("Cozinha do Norte", x: 0.2)])
        #expect(scan.matchedCount == 1)
        #expect(scan.reviewCount == 1)
        #expect(scan.firstToReview?.readText == "Cozinha do Norte")
    }

    @Test func `the same book is never used twice`() {
        let scan = scan([spine("Montanhas de Papel", x: 0), spine("Montanhas de Papel", x: 0.2)])
        #expect(scan.items.compactMap(\.matchedBook?.id) == ["book.3"])
    }

    @Test func `prefers the reading that the library recognizes`() {
        var upsideDown = spine("SEJJAM SEP MIDJAJ O", x: 0)
        upsideDown.direction = .bottomToTop
        upsideDown.alternatives = [spine("O Jardim das Marés", x: 0)]
        let scan = scan([upsideDown])
        #expect(scan.items.first?.matchedBook?.id == "book.1")
        #expect(scan.items.first?.spine.direction == .topToBottom)
    }

    @Test func `confirming a book takes it from the other spine`() {
        var scan = scan([spine("Montanhas de Papel", x: 0), spine("Ilegível", x: 0.2)])
        scan.confirm(library[2], for: scan.items[1].id)
        #expect(scan.items.map { $0.matchedBook?.id } == [nil, "book.3"])
    }

    @Test func `keeps the cover of a book found on the internet`() {
        var scan = scan([spine("Cozinha do Norte", x: 0)])
        let book = Book.sample("9", "Cozinha do Norte")
        scan.confirm(book, cover: TestSupport.image(), for: scan.items[0].id)
        #expect(scan.cover(of: book.id) != nil)
        scan.confirm(library[0], for: scan.items[0].id)
        #expect(scan.cover(of: library[0].id) == nil)
    }

    @Test func `knows when the phone read the photo by itself`() {
        var approximate = spine("Montanhas de Papel", x: 0)
        approximate.isApproximate = true
        #expect(scan([approximate]).isApproximate)
        #expect(!scan([spine("Montanhas de Papel", x: 0)]).isApproximate)
    }

    @Test func `readings keep the order and the proportions of the photo`() {
        let scan = scan([spine("Montanhas de Papel", x: 0), spine("História das Ferrovias", x: 0.2)])
        #expect(scan.readings.map(\.book.id) == ["book.3", "book.2"])
        #expect(scan.readings.allSatisfy { $0.book.measuredHeight == 1 && ($0.book.measuredThickness ?? 0) > 0 })
    }

    @Test func `spines are turned according to the direction of the text`() {
        var upwards = spine("Montanhas de Papel", x: 0.2)
        upwards.direction = .bottomToTop
        let scan = scan([spine("História das Ferrovias", x: 0), upwards])
        #expect(scan.items.map { scan.image(of: $0)?.imageOrientation } == [.left, .right])
    }
}
