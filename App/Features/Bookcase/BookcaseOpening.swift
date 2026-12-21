import CoreGraphics
import Foundation

/// Timing of the opening: the books land on the shelves from left to right while the camera pulls back, and the
/// piles on top come last.
struct BookcaseOpening {
    enum Phase { case title, books, finished }

    static let minimumTitleDuration = 0.55
    /// The books start without the slowest drawings rather than leaving the title on screen.
    static let maximumTitleDuration = 1.6
    static let fallDuration = 0.5
    static let flightDuration = 1.75
    /// When the title, the categories and the tab bar arrive.
    static let interfaceDelay = 1.3
    static let startingZoom: CGFloat = 0.41

    private static let sweep = 0.75
    private static let climb = 0.3
    private static let jitter = 0.12

    /// When a book starts to fall. `frame` is in bookcase coordinates, with the piles above zero.
    static func delay(of frame: CGRect, seed: Int) -> Double {
        let across = min(1, max(0, frame.midX / BookcaseWorld.size.width))
        let up = min(1, max(0, 1 - frame.maxY / BookcaseWorld.size.height))
        let pile = frame.maxY <= 0 ? Double(-frame.maxY / BookcaseWorld.pileHeight) * 0.2 : 0
        return sweep * across + climb * up + pile + jitter * Double(stableHash(seed, salt: 31) % 100) / 100
    }
}
