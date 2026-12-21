import Foundation

/// Finds which catalogue book a title read from a photo refers to, tolerating reading mistakes.
struct TitleMatcher {
    struct Match: Equatable {
        enum Confidence { case certain, doubtful }

        var book: Book
        var score: Double
        var confidence: Confidence { score >= TitleMatcher.certainScore ? .certain : .doubtful }
    }

    static let certainScore = 0.74
    static let doubtfulScore = 0.5
    /// Chosen with a list of 484 real books: a new book is taken for another one three times less often than without
    /// it, and titles read with mistakes are still found.
    private static let strangerPenalty = 0.6

    private struct Candidate {
        let book: Book
        let titleWords: [String]
        let shortTitleWords: [String]
        let authorWords: [String]
        /// Everything that may be written on this book.
        let knownWords: [String]
    }

    private let candidates: [Candidate]
    private static let stopWords: Set<String> = [
        "a", "o", "as", "os", "e", "de", "da", "do", "das", "dos", "em", "na", "no", "um", "uma", "para", "por", "com",
        "the", "of", "and", "to", "in", "an", "vol", "volume",
    ]

    init(_ books: [Book]) {
        candidates = books.map { book in
            let titleWords = Self.words(book.title), authorWords = Self.words(book.author)
            return Candidate(
                book: book, titleWords: titleWords, shortTitleWords: Self.words(BookTitle.short(book.title)),
                authorWords: authorWords, knownWords: titleWords + authorWords + Self.words(book.publisher))
        }
    }

    /// Best catalogue match, or `nil` when nothing is similar enough. `excluding` holds books already matched
    /// in the same photo.
    func bestMatch(title: String, author: String = "", excluding: Set<String> = []) -> Match? {
        let titleWords = Self.words(title), authorWords = Self.words(author)
        guard !titleWords.isEmpty else { return nil }
        let best = candidates.lazy
            .filter { !excluding.contains($0.book.id) }
            .map { Match(book: $0.book, score: Self.score($0, titleWords: titleWords, authorWords: authorWords)) }
            .max { $0.score < $1.score }
        guard let best, best.score >= Self.doubtfulScore else { return nil }
        return best
    }

    /// Same, but for loose text that mixes title, author and publisher, as read from a spine.
    func bestMatch(inText text: String, excluding: Set<String> = []) -> Match? {
        let words = Self.words(text)
        guard !words.isEmpty else { return nil }
        let best = candidates.lazy
            .filter { !excluding.contains($0.book.id) }
            .map { Match(book: $0.book, score: Self.score($0, inWords: words)) }
            .max { $0.score < $1.score }
        guard let best, best.score >= Self.doubtfulScore else { return nil }
        return best
    }

    /// How much of the title is in the text. Short titles need the author too, because they appear by accident.
    private static func score(_ candidate: Candidate, inWords words: [String]) -> Double {
        func found(_ wanted: [String]) -> Double {
            let total = wanted.reduce(0) { $0 + $1.count }
            let present = wanted.reduce(0.0) { sum, word in
                sum + Double(word.count) * (words.map { likeness(word, $0) }.max() ?? 0)
            }
            return total == 0 ? 0 : present / Double(total)
        }
        let title = found(candidate.shortTitleWords)
        guard title > 0.4 else { return 0 }
        let sharesAuthor = candidate.authorWords.contains { word in
            word.count > 3 && words.contains { isSameWord(word, $0) }
        }
        let isShort = candidate.shortTitleWords.reduce(0) { $0 + $1.count } < 9
        // Among titles that are entirely in the text, the longest one explains it best.
        let explained =
            Double(candidate.shortTitleWords.reduce(0) { $0 + $1.count })
            / Double(max(1, words.reduce(0) { $0 + $1.count }))
        let base = title * (isShort && !sharesAuthor ? 0.62 : 0.8) + min(0.1, explained * 0.12)
        return min(1, base + (sharesAuthor ? 0.12 : 0)) * familiarity(of: words, to: candidate)
    }

    private static func score(_ candidate: Candidate, titleWords: [String], authorWords: [String]) -> Double {
        let title =
            max(
                similarity(titleWords, candidate.titleWords),
                similarity(titleWords, candidate.shortTitleWords) * 0.98
            ) * familiarity(of: titleWords, to: candidate)
        guard title > 0.3, !authorWords.isEmpty, !candidate.authorWords.isEmpty else { return title }
        // One shared surname is enough; the spine rarely carries the full name.
        let sharesAuthor = authorWords.contains { word in
            word.count > 2 && candidate.authorWords.contains { isSameWord(word, $0) }
        }
        return min(1, max(0, title + (sharesAuthor ? 0.12 : -0.16)))
    }

    /// Falls with the words of the photo that are nowhere on this book: "Cozinha do Norte" is not "A Cozinha", and
    /// a new book by an author is not that author's biography.
    private static func familiarity(of words: [String], to candidate: Candidate) -> Double {
        let total = words.reduce(0) { $0 + $1.count }
        let strange = words.filter { word in !candidate.knownWords.contains { isSameWord(word, $0) } }
        return 1 - strangerPenalty * Double(strange.reduce(0) { $0 + $1.count }) / Double(max(1, total))
    }

    /// Dice coefficient weighted by word length, so "Teologia" counts more than "Jó".
    private static func similarity(_ lhs: [String], _ rhs: [String]) -> Double {
        guard !lhs.isEmpty, !rhs.isEmpty else { return 0 }
        var remaining = rhs
        var shared = 0.0
        for word in lhs {
            let closest = remaining.indices.map { (index: $0, likeness: likeness(word, remaining[$0])) }
                .max { $0.likeness < $1.likeness }
            guard let closest, closest.likeness > 0 else { continue }
            shared += Double(word.count + remaining[closest.index].count) * closest.likeness
            remaining.remove(at: closest.index)
        }
        let total = lhs.reduce(0) { $0 + $1.count } + rhs.reduce(0) { $0 + $1.count }
        return shared / Double(total)
    }

    static func words(_ text: String) -> [String] {
        let all = text.normalized.split(separator: " ").map(String.init)
        let meaningful = all.filter { !stopWords.contains($0) }
        return meaningful.isEmpty ? all : meaningful
    }

    static func isSameWord(_ lhs: String, _ rhs: String) -> Bool { likeness(lhs, rhs) > 0 }

    /// 1 for equal words, less for each reading mistake, 0 for different words. A mistake weighs more in a short
    /// word: "Norte" and "Morte" may well be two words.
    static func likeness(_ lhs: String, _ rhs: String) -> Double {
        if lhs == rhs { return 1 }
        let longest = max(lhs.count, rhs.count)
        guard longest >= 5, abs(lhs.count - rhs.count) <= 2 else { return 0 }
        let mistakes = editDistance(lhs, rhs)
        return mistakes <= (longest >= 9 ? 2 : 1) ? 1 - Double(mistakes) / Double(longest) : 0
    }

    static func editDistance(_ lhs: String, _ rhs: String) -> Int {
        let left = Array(lhs), right = Array(rhs)
        guard !left.isEmpty, !right.isEmpty else { return max(left.count, right.count) }
        var previous = Array(0...right.count)
        for (row, leftCharacter) in left.enumerated() {
            var current = [row + 1]
            for (column, rightCharacter) in right.enumerated() {
                let substitution = previous[column] + (leftCharacter == rightCharacter ? 0 : 1)
                current.append(min(substitution, previous[column + 1] + 1, current[column] + 1))
            }
            previous = current
        }
        return previous[right.count]
    }
}
