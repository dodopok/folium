import CoreGraphics
import Testing

@testable import Folium

struct SpineGroupingTests {
    private func line(
        _ text: String, x: CGFloat, y: CGFloat = 0.2, width: CGFloat = 0.03, height: CGFloat = 0.4,
        confidence: Float = 1, _ direction: TextDirection = .bottomToTop, turn: PhotoTurn = .none
    ) -> TextLine {
        TextLine(
            text: text, box: CGRect(x: x, y: y, width: width, height: height), confidence: confidence,
            direction: direction, turn: turn)
    }

    @Test func `lines side by side are different spines, from left to right`() {
        let spines = SpineGrouping.spines(from: [line("Segundo", x: 0.3), line("Primeiro", x: 0.1)])
        #expect(spines.map(\.title) == ["Primeiro", "Segundo"])
    }

    @Test func `lines one above the other belong to the same spine and follow the reading direction`() {
        let upwards = SpineGrouping.spines(from: [
            line("Autora", x: 0.1, y: 0.1, width: 0.015, height: 0.2), line("Título", x: 0.1, y: 0.5),
        ])
        #expect(upwards.map(\.transcript) == ["Título Autora"])
        #expect(upwards.first?.title == "Título")
        let downwards = SpineGrouping.spines(from: [
            line("Autora", x: 0.1, y: 0.7, width: 0.015, height: 0.2, .topToBottom),
            line("Título", x: 0.1, y: 0.2, .topToBottom),
        ])
        #expect(downwards.map(\.transcript) == ["Título Autora"])
    }

    @Test func `keeps the other readings of the same spine as alternatives`() throws {
        let spines = SpineGrouping.spines(from: [
            line("COLOSA", x: 0.1, confidence: 0.3), line("TEOLOGIA", x: 0.1, .topToBottom, turn: .counterclockwise),
        ])
        let spine = try #require(spines.first)
        #expect(spines.count == 1)
        #expect(spine.title == "TEOLOGIA")
        #expect(spine.direction == .topToBottom)
        #expect(spine.alternatives.map(\.title) == ["COLOSA"])
    }

    @Test func `books lying flat come after the standing ones`() {
        let spines = SpineGrouping.spines(from: [
            line("Deitado", x: 0.6, y: 0.7, width: 0.3, height: 0.04, .horizontal), line("Em pé", x: 0.1),
        ])
        #expect(spines.map(\.isLyingFlat) == [false, true])
    }

    @Test func `horizontal text over a standing spine is part of its art`() {
        let spines = SpineGrouping.spines(from: [
            line("Título", x: 0.1, width: 0.06), line("Selo", x: 0.11, y: 0.5, width: 0.04, height: 0.01, .horizontal),
        ])
        #expect(spines.map(\.title) == ["Título"])
    }

    @Test func `ignores what is not a word`() {
        #expect(SpineGrouping.spines(from: [line("|1", x: 0.1), line("Borrão", x: 0.3, confidence: 0.1)]).isEmpty)
    }
}

struct TextReaderTests {
    @Test func `the direction follows the text`() {
        let start = CGPoint(x: 100, y: 100)
        #expect(TextDirection(from: start, to: CGPoint(x: 300, y: 120)) == .horizontal)
        #expect(TextDirection(from: start, to: CGPoint(x: 110, y: 400)) == .topToBottom)
        #expect(TextDirection(from: start, to: CGPoint(x: 110, y: 10)) == .bottomToTop)
    }

    @Test func `points of a turned photo return to the original one`() {
        // The top left corner of the original goes to the top right when it turns clockwise.
        #expect(PhotoTurn.clockwise.original(CGPoint(x: 1, y: 0)) == .zero)
        #expect(PhotoTurn.counterclockwise.original(CGPoint(x: 0, y: 1)) == .zero)
        #expect(PhotoTurn.none.original(CGPoint(x: 0.2, y: 0.7)) == CGPoint(x: 0.2, y: 0.7))
    }
}
