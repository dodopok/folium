import Foundation

/// Shortens titles for spines and lists without ever cutting a word in half.
enum BookTitle {
    private static let subtitleSeparators = [":", ". ", " - ", " – "]
    private static let droppablePrefixes = ["Livro ", "Box "]
    /// Words that look unfinished at the end of a shortened title.
    private static let danglingWords: Set<String> = [
        "e", "é", "de", "da", "do", "das", "dos", "a", "o", "as", "os", "em", "na", "no", "para", "por", "um", "uma",
        "the", "of", "to", "in", "and",
    ]

    /// Drops the subtitle: "Em Defesa de Cristo: Um Jornalista…" → "Em Defesa de Cristo".
    static func short(_ title: String) -> String {
        var result = title
        for separator in subtitleSeparators {
            if let range = result.range(of: separator) { result = String(result[..<range.lowerBound]) }
        }
        for prefix in droppablePrefixes where result.hasPrefix(prefix) { result.removeFirst(prefix.count) }
        return result.trimmed.isEmpty ? title : result.trimmed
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
