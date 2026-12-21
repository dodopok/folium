import CoreGraphics
import Testing
import UIKit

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

/// Uses a window of the running app, because iOS drops the animations of views that are not on screen.
@MainActor
final class BookcaseOpeningPlaybackTests {
    private let state = BookcaseState()
    private let view: BookcaseView
    private let window: UIWindow

    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        view = BookcaseView(state: state)
        view.frame = window.bounds
        window.addSubview(view)
        window.isHidden = false
        window.layoutIfNeeded()
        let books = [Book.sample("1", shelf: "A1"), .sample("2", shelf: "D5")]
        view.show(BookcaseLayout(books: books, confirmedShelves: [], comics: []), books: books)
        state.view = view
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condition())
    }

    private var fallingBooks: Int {
        var count = 0
        view.forEachBookLayer { _, layer in if layer.animation(forKey: "opening") != nil { count += 1 } }
        return count
    }

    @Test func `ends on the whole bookcase and plays only once`() async throws {
        let opening = Task { await state.playOpening() }
        try await wait(until: { state.opening == .books })
        #expect(fallingBooks == 2)
        #expect(view.camera != view.viewport.farCamera)
        await opening.value
        #expect(state.opening == .finished)
        try await wait(until: { view.camera == view.viewport.farCamera })
        await state.playOpening()
        #expect(state.opening == .finished)
    }

    @Test func `a touch skips it`() async throws {
        let opening = Task { await state.playOpening() }
        try await wait(until: { state.opening == .books })
        view.touchesBegan([], with: nil)
        #expect(state.opening == .finished)
        #expect(fallingBooks == 0)
        #expect(view.world.opacity == 1)
        try await wait(until: { view.camera == view.viewport.farCamera })
        await opening.value
    }
}
