import Foundation

/// Guesses the title of a cover: the largest letters are almost always the title.
enum CoverTextParser {
    static func book(from lines: [TextLine]) -> RecognizedBook? {
        let readable = lines.filter { $0.confidence > 0.3 && $0.text.contains(where: \.isLetter) }
        guard let largest = readable.map(\.letterHeight).max() else { return nil }
        let title = readable.filter { $0.letterHeight > largest * 0.62 }.map(\.text).joined(separator: " ")
        let transcript = readable.map(\.text).joined(separator: " ")
        return RecognizedBook(
            title: title.tidiedCapitals, isbn: ISBN.first(in: lines.map(\.text).joined(separator: "\n"))?.value ?? "",
            confidence: .low, transcript: transcript)
    }
}

extension String {
    /// Covers are often printed in capitals: "O PEREGRINO" → "O Peregrino".
    var tidiedCapitals: String {
        guard contains(where: \.isLetter), self == uppercased() else { return self }
        let connectors: Set<String> = [
            "a", "o", "as", "os", "e", "de", "da", "do", "das", "dos", "em", "na", "no", "of", "the",
        ]
        return lowercased().split(separator: " ").enumerated()
            .map {
                $0.offset > 0 && connectors.contains(String($0.element))
                    ? String($0.element) : String($0.element).capitalizingFirstLetter
            }
            .joined(separator: " ")
    }
}
