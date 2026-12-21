import CoreGraphics
import Testing

@testable import Folium

struct BookcaseOpeningTests {
    private func delay(x: CGFloat, y: CGFloat) -> Double {
        BookcaseOpening.delay(of: CGRect(x: x, y: y, width: 12, height: 100), seed: 1)
    }

    @Test func `books land from left to right and from the bottom up`() {
        #expect(delay(x: 100, y: 600) < delay(x: 1300, y: 600))
        #expect(delay(x: 100, y: 600) < delay(x: 100, y: 20))
    }

    @Test func `piles grow from the bottom`() {
        let low = BookcaseOpening.delay(of: CGRect(x: 20, y: -10, width: 130, height: 10), seed: 1)
        let high = BookcaseOpening.delay(of: CGRect(x: 20, y: -110, width: 130, height: 10), seed: 1)
        #expect(low < high)
    }

    @Test func `the last book lands before the camera stops`() {
        let last = BookcaseOpening.delay(of: CGRect(x: 1496, y: -132, width: 12, height: 10), seed: 1)
        #expect(last + BookcaseOpening.fallDuration <= BookcaseOpening.flightDuration + 0.1)
    }
}

@MainActor
struct BookHighlightTests {
    @Test(arguments: [
        (BookHighlight.author("Lia Prado"), "Lia\nPrado"),
        (.author("C. S. Lewis"), "C. S.\nLewis"), (.author("Agostinho"), "Agostinho"), (.rare, "Raros"),
    ])
    func `author names break before the surname`(highlight: BookHighlight, label: String) {
        #expect(highlight.shortLabel == label)
    }

    @Test func `each colour is represented by its closest book`() {
        var strong = Book.sample("1"), pale = Book.sample("2")
        strong.spineColors = ["3B72AE"]
        pale.spineColors = ["5E8AA8"]
        let examples = BookTone.examples(in: [pale, strong])
        #expect(examples[.blue]?.id == strong.id)
        #expect(examples[.red] == nil)
    }
}
