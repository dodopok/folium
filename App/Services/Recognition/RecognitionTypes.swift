import CoreGraphics
import Foundation
import UIKit

enum RecognitionConfidence: String, Codable, Comparable {
    case low, medium, high

    private var rank: Int { [.low: 0, .medium: 1, .high: 2][self]! }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

/// What was read from a photo of a cover, a spine or a title page.
struct RecognizedBook: Equatable {
    var title = ""
    var subtitle = ""
    var author = ""
    var publisher = ""
    var year = ""
    var isbn = ""
    var confidence = RecognitionConfidence.low
    /// Everything that could be read, when the title could not be told apart from the rest.
    var transcript = ""

    var fullTitle: String { subtitle.isEmpty ? title : "\(title): \(subtitle)" }
}

/// One spine found in the photo of a shelf.
struct RecognizedSpine: Equatable {
    /// Position in the photo, from 0 to 1, with the origin at the top left.
    var box: CGRect
    /// Exact outline of the spine, which may lean. The phone alone only finds the text, not the outline.
    var corners: PhotoCorners?
    /// Something in front hides part of the spine.
    var isCovered = false
    var title = ""
    var author = ""
    var publisher = ""
    var isLyingFlat = false
    var isLegible = true
    var transcript = ""
    /// How the title is printed on a standing spine.
    var direction = TextDirection.topToBottom
    /// Read by the phone alone, which makes more mistakes than Claude.
    var isApproximate = false
    /// Other readings of the same spine. Only the library can tell which one makes sense.
    var alternatives: [RecognizedSpine] = []
}

struct RecognizedComic: Equatable {
    var series: String
    var number: Int?
    /// Other issues it could be, best guess first.
    var alternatives: [Int] = []
    var confidence = RecognitionConfidence.low
}

/// Reads books and comics from photos.
protocol Recognizer: Sendable {
    /// `nil` when there is no book in the photo.
    func book(in photo: UIImage) async throws -> RecognizedBook?
    func spines(in photo: UIImage) async throws -> [RecognizedSpine]
    func comic(in photo: UIImage) async throws -> RecognizedComic?
}

/// Tries the first recognizer and falls back to the second when it is unavailable.
struct FallbackRecognizer: Recognizer {
    let primary: any Recognizer
    let fallback: any Recognizer

    func book(in photo: UIImage) async throws -> RecognizedBook? {
        try await attempt { try await $0.book(in: photo) }
    }

    func spines(in photo: UIImage) async throws -> [RecognizedSpine] {
        try await attempt { try await $0.spines(in: photo) }
    }

    func comic(in photo: UIImage) async throws -> RecognizedComic? {
        try await attempt { try await $0.comic(in: photo) }
    }

    private func attempt<Result>(_ recognize: (any Recognizer) async throws -> Result) async throws -> Result {
        do {
            return try await recognize(primary)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A cancelled request fails with an error of its own, and nobody is waiting for the answer anymore.
            try Task.checkCancellation()
            return try await recognize(fallback)
        }
    }
}
