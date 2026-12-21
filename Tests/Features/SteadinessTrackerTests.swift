import CoreGraphics
import Testing

@testable import Folium

struct SteadinessTrackerTests {
    private let outline = CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.6)
    private let dark = FrameSignature(cells: Array(repeating: 0.2, count: 144))
    private let bright = FrameSignature(cells: Array(repeating: 0.8, count: 144))

    @Test func `photographs only after the cover is still`() {
        var tracker = SteadinessTracker()
        #expect(tracker.update(outline: nil, signature: nil, at: 0) == .searching)
        #expect(tracker.update(outline: outline, signature: dark, at: 1) == .holding)
        #expect(tracker.update(outline: outline, signature: dark, at: 1.3) == .holding)
        #expect(tracker.update(outline: outline, signature: dark, at: 1.8) == .steady)
    }

    @Test func `moving starts the wait again`() {
        var tracker = SteadinessTracker()
        _ = tracker.update(outline: outline, signature: dark, at: 0)
        _ = tracker.update(outline: outline.offsetBy(dx: 0.1, dy: 0), signature: dark, at: 0.6)
        #expect(tracker.update(outline: outline.offsetBy(dx: 0.1, dy: 0), signature: dark, at: 0.9) == .holding)
    }

    @Test func `the same cover is not photographed twice, another one is`() {
        var tracker = SteadinessTracker()
        _ = tracker.update(outline: outline, signature: dark, at: 0)
        #expect(tracker.update(outline: outline, signature: dark, at: 1) == .steady)
        tracker.markCaptured()
        #expect(tracker.update(outline: outline, signature: dark, at: 3) == .alreadyCaptured)
        #expect(tracker.update(outline: outline, signature: bright, at: 4) == .holding)
        #expect(tracker.update(outline: outline, signature: bright, at: 5) == .steady)
    }

    @Test func `after undo the same cover is accepted again`() {
        var tracker = SteadinessTracker()
        _ = tracker.update(outline: outline, signature: dark, at: 0)
        tracker.markCaptured()
        tracker.forgetCaptured()
        _ = tracker.update(outline: outline, signature: dark, at: 1)
        #expect(tracker.update(outline: outline, signature: dark, at: 2) == .steady)
    }
}
