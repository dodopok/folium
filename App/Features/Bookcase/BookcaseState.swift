import SwiftUI

/// Bridge between the UIKit bookcase and the SwiftUI screens around it.
@MainActor @Observable
final class BookcaseState {
    static let mapSize = CGSize(width: 104, height: 62)

    /// Opacity of the interface shown from afar and up close.
    var farOpacity: Double = 1
    var nearOpacity: Double = 0
    /// White rectangle on the map, in map points.
    var mapWindow = CGRect(origin: .zero, size: mapSize)

    /// Book raised under the finger.
    var browsedBookID: String?
    /// Book being pointed at, with everything else faded.
    var locatedBookID: String?
    var isRandomPick = false
    var highlight: BookHighlight?
    var showsTones = false
    /// Where the touched spine was, so the cover grows from there.
    var transitionSource = CGRect.zero

    private(set) var opening = BookcaseOpening.Phase.title

    @ObservationIgnored weak var view: BookcaseView?

    /// Plays once each time the app starts, over the bookcase that is already in place.
    func playOpening() async {
        guard opening == .title else { return }
        guard let view, !UIAccessibility.isReduceMotionEnabled else {
            withAnimation(.easeOut(duration: 0.3)) { opening = .finished }
            return
        }
        view.prepareOpening()
        async let minimumTime: Void? = try? Task.sleep(for: .seconds(BookcaseOpening.minimumTitleDuration))
        await BookcaseDrawing.waitUntilIdle(timeout: BookcaseOpening.maximumTitleDuration)
        _ = await minimumTime
        withAnimation(.easeOut(duration: 0.3)) { opening = .books }
        view.playOpening()
        try? await Task.sleep(for: .seconds(BookcaseOpening.interfaceDelay))
        guard opening == .books else { return }
        Haptics.light()
        withAnimation(.sheet) { opening = .finished }
    }

    func finishOpening() {
        withAnimation(.sheet) { opening = .finished }
        view?.finishOpening()
    }

    func clearSelection() {
        locatedBookID = nil
        browsedBookID = nil
        isRandomPick = false
    }

    func clearHighlight() {
        highlight = nil
        showsTones = false
    }
}
