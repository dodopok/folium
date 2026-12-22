import CoreGraphics
import Testing

@testable import Folium

struct SpineGroupingTests {
    private func line(
        _ text: String, x: CGFloat, y: CGFloat = 0.2, width: CGFloat = 0.03, height: CGFloat = 0.4,
        confidence: Float = 1, _ direction: TextDirection = .bottomToTop, turn: PhotoTurn = .none, lean: CGFloat = 0
    ) -> TextLine {
        TextLine(
            text: text, box: CGRect(x: x, y: y, width: width, height: height), confidence: confidence,
            direction: direction, turn: turn, lean: lean)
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

    @Test func `books that lean on each other are different spines`() {
        // Each box is wide because the text is slanted, and covers most of the next one.
        let spines = SpineGrouping.spines(from: [
            line("Primeiro", x: 0.1, width: 0.14, lean: 0.3), line("Segundo", x: 0.15, width: 0.14, lean: 0.3),
            line("Terceiro", x: 0.2, width: 0.14, lean: 0.3),
        ])
        #expect(spines.map(\.title) == ["Primeiro", "Segundo", "Terceiro"])
    }

    @Test func `the author at the end of a leaning spine stays with its title`() {
        let spines = SpineGrouping.spines(from: [
            line("Título", x: 0.1, y: 0.2, width: 0.11, height: 0.3, .topToBottom, lean: 0.3),
            line("Autora", x: 0.205, y: 0.55, width: 0.05, height: 0.1, .topToBottom, lean: 0.3),
        ])
        #expect(spines.map(\.transcript) == ["Título Autora"])
    }

    @Test func `a title in two lines is one spine`() {
        let spines = SpineGrouping.spines(from: [
            line("As Marés", x: 0.135, .topToBottom), line("do Jardim", x: 0.1, .topToBottom),
        ])
        #expect(spines.count == 1)
    }

    @Test func `leaves out the shelves above and below`() {
        let spines = SpineGrouping.spines(from: [
            line("Acima", x: 0.1, y: 0, height: 0.1), line("Um", x: 0.1), line("Dois", x: 0.2),
            line("Três", x: 0.3), line("Quatro", x: 0.4), line("Abaixo", x: 0.3, y: 0.92, height: 0.08),
            line("Pilha de baixo", x: 0.6, y: 0.95, width: 0.3, height: 0.03, .horizontal),
            line("Deitado", x: 0.6, y: 0.14, width: 0.3, height: 0.04, .horizontal),
        ])
        #expect(spines.map(\.title) == ["Dois", "Três", "Quatro", "Deitado"])
    }

    @Test func `the publisher at the foot of a spine is not a book lying flat`() {
        let spines = SpineGrouping.spines(from: [
            line("Título", x: 0.1, width: 0.04),
            line("Editora", x: 0.1, y: 0.64, width: 0.04, height: 0.01, .horizontal),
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

    @Test func `measures how much the text leans`() {
        let start = CGPoint(x: 0.1, y: 0.2)
        #expect(abs(TextDirection.topToBottom.lean(from: start, to: CGPoint(x: 0.2, y: 0.6)) - 0.25) < 0.001)
        #expect(abs(TextDirection.horizontal.lean(from: start, to: CGPoint(x: 0.5, y: 0.24)) - 0.1) < 0.001)
        let slanted = TextLine(
            text: "Título", box: CGRect(x: 0.1, y: 0.2, width: 0.13, height: 0.4), confidence: 1,
            direction: .topToBottom, lean: 0.25)
        #expect(abs(slanted.letterHeight - 0.03) < 0.001)
    }

    @Test func `points of a turned photo return to the original one`() {
        // The top left corner of the original goes to the top right when it turns clockwise.
        #expect(PhotoTurn.clockwise.original(CGPoint(x: 1, y: 0)) == .zero)
        #expect(PhotoTurn.counterclockwise.original(CGPoint(x: 0, y: 1)) == .zero)
        #expect(PhotoTurn.none.original(CGPoint(x: 0.2, y: 0.7)) == CGPoint(x: 0.2, y: 0.7))
    }
}
