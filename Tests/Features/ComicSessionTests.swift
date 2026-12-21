import Testing
import UIKit

@testable import Folium

@MainActor
struct ComicSessionTests {
    private let store = TestSupport.store()

    private func session(_ comic: RecognizedComic?) -> ComicSession {
        ComicSession(library: store, recognizer: StubRecognizer(comic: comic))
    }

    private func issue(_ number: Int?, _ confidence: RecognitionConfidence, alternatives: [Int] = []) -> RecognizedComic
    {
        RecognizedComic(
            series: MonicaJovem.series, number: number, alternatives: alternatives, confidence: confidence)
    }

    @Test func `a clear number goes straight to the collection`() async {
        let session = session(issue(37, .high))
        await session.read(TestSupport.image())
        #expect(session.state == .waiting)
        #expect(session.entries.map(\.number) == [37])
        #expect(store.monicaJovemIssues[37] != nil)
    }

    @Test func `asks when in doubt and adds the answer`() async {
        let session = session(issue(12, .medium, alternatives: [72, 12]))
        await session.read(TestSupport.image())
        guard case .asking(let question) = session.state else {
            Issue.record("should have asked")
            return
        }
        #expect(question.options == [12, 72])
        #expect(store.monicaJovemIssues.isEmpty)
        session.answer(number: 72)
        #expect(store.monicaJovemIssues.keys.sorted() == [72])
        #expect(session.state == .waiting)
    }

    @Test func `an unreadable cover asks without guesses and can be skipped`() async {
        let session = session(nil)
        await session.read(TestSupport.image())
        guard case .asking(let question) = session.state else {
            Issue.record("should have asked")
            return
        }
        #expect(question.options.isEmpty)
        #expect(question.series == MonicaJovem.series)
        session.skip()
        #expect(session.entries.isEmpty)
        #expect(session.state == .waiting)
    }

    @Test func `notices a repeated issue and undoes it`() async {
        let session = session(issue(5, .high))
        await session.read(TestSupport.image())
        await session.read(TestSupport.image())
        #expect(session.entries.map(\.wasDuplicate) == [false, true])
        session.undo()
        #expect(store.monicaJovemIssues[5] != nil)
        session.undo()
        #expect(store.monicaJovemIssues.isEmpty)
    }
}
