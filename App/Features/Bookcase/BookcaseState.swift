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

    @ObservationIgnored weak var view: BookcaseView?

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
