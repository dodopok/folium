import Foundation

/// Shortens titles for spines and lists without ever cutting a word in half.
enum BookTitle {
    private static let subtitleSeparators = [":", ". ", " - ", " – "]
    private static let droppablePrefixes = ["Livro ", "Box "]
    /// Shop note that is never printed on the book: "(PORTUGUESE)", "(Em Portuguese do Brasil)".
    private static let editionNote = #"\((em )?portugu[^)]*\)?"#
    /// Words that look unfinished at the end of a shortened title.
    private static let danglingWords: Set<String> = [
        "e", "é", "de", "da", "do", "das", "dos", "a", "o", "as", "os", "em", "na", "no", "para", "por", "um", "uma",
        "the", "of", "to", "in", "and",
    ]

    /// Drops the subtitle: "Em Defesa de Cristo: Um Jornalista…" → "Em Defesa de Cristo".
    ///
    /// Shops sometimes put the author first, "ANA LIMA - MARÉS- (PORTUGUESE) - BRAZIL", which would leave only the name.
    static func short(_ title: String, author: String = "") -> String {
        let title = withoutEditionNote(droppingAuthor(author, from: title))
        var result = title
        for separator in subtitleSeparators {
            if let range = result.range(of: separator) { result = String(result[..<range.lowerBound]) }
        }
        for prefix in droppablePrefixes where result.hasPrefix(prefix) { result.removeFirst(prefix.count) }
        result = result.replacingOccurrences(of: #"\s*[-–]\s*$"#, with: "", options: .regularExpression).trimmed
        return result.isEmpty ? title : result
    }

    static func withoutEditionNote(_ title: String) -> String {
        let clean = title.replacingOccurrences(
            of: editionNote, with: "", options: [.regularExpression, .caseInsensitive]
        ).trimmed
        return clean.isEmpty ? title : clean
    }

    /// "ANA LIMA - MARÉS" → "MARÉS".
    static func droppingAuthor(_ author: String, from title: String) -> String {
        guard !author.trimmed.isEmpty else { return title }
        let name = NSRegularExpression.escapedPattern(for: author.trimmed)
        let clean = title.replacingOccurrences(
            of: #"^\s*"# + name + #"\s*[-–]\s*"#, with: "", options: [.regularExpression, .caseInsensitive]
        ).trimmed
        return clean.isEmpty ? title : clean
    }

    /// Fits two lines of a list: the whole title, without the subtitle, or cut between words.
    static func compact(_ title: String, limit: Int = 58) -> String {
        guard title.count > limit else { return title }
        let short = short(title)
        var result = short
        while result.count > limit {
            let shorter = droppingLastWord(result)
            guard shorter != result else { break }
            result = shorter
        }
        return result == short ? short : result + "…"
    }

    /// Removes the last word and whatever would be left dangling. Returns the same text when only one word is left.
    static func droppingLastWord(_ title: String) -> String {
        var words = title.split(separator: " ").map(String.init)
        guard words.count > 1 else { return title }
        words.removeLast()
        while words.count > 1, let last = words.last, danglingWords.contains(last.lowercased()) { words.removeLast() }
        return words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",;-?! "))
    }
}
