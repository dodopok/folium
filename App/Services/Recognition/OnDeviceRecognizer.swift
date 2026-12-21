import UIKit

/// Reads photos without the internet. Less precise than Claude, but always available.
struct OnDeviceRecognizer: Recognizer {
    func book(in photo: UIImage) async throws -> RecognizedBook? {
        guard let image = photo.cgImage else { return nil }
        var lines = try await TextReader.lines(in: image)
        if lines.isEmpty { lines = try await self.lines(in: image, turns: [.clockwise, .counterclockwise]) }
        return CoverTextParser.book(from: lines)
    }

    func spines(in photo: UIImage) async throws -> [RecognizedSpine] {
        guard let image = photo.cgImage else { return [] }
        return SpineGrouping.spines(from: try await lines(in: image, turns: PhotoTurn.allCases))
    }

    func comic(in photo: UIImage) async throws -> RecognizedComic? {
        guard let image = photo.cgImage else { return nil }
        return ComicTextParser.comic(from: try await TextReader.lines(in: image))
    }

    private func lines(in image: CGImage, turns: [PhotoTurn]) async throws -> [TextLine] {
        var lines: [TextLine] = []
        for turn in turns { lines += try await TextReader.lines(in: image, turn: turn) }
        return lines
    }
}
