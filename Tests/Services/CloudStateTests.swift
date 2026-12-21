import Foundation
import Testing

@testable import Folium

struct CloudStateTests {
    @Test func `refused records are tried again once, even after the app closes`() {
        let directory = TestSupport.temporaryDirectory()
        CloudStateStore(directory: directory).update { state in
            state.refused("book.2")
            state.refused("book.1")
            state.refused("book.1")
        }
        let reopened = CloudStateStore(directory: directory)
        var retried: [String] = []
        reopened.update { retried = $0.takeRefused() }
        #expect(retried == ["book.1", "book.2"])
        reopened.update { retried = $0.takeRefused() }
        #expect(retried.isEmpty)
    }

    @Test func `a saved record no longer waits`() {
        var state = CloudState()
        state.refused("book.1")
        state.saved("book.1", systemFields: Data([1]))
        #expect(state.takeRefused().isEmpty)
        #expect(state.systemFields["book.1"] == Data([1]))
    }

    @Test func `reads a file from before refused records existed`() throws {
        let state = try JSONDecoder().decode(CloudState.self, from: Data(#"{"systemFields":{}}"#.utf8))
        #expect(state.refusedIDs == nil)
    }
}
