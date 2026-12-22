import Foundation

/// Finds which catalogue book a title read from a photo refers to, tolerating reading mistakes.
struct TitleMatcher {
    struct Match: Equatable {
        enum Confidence { case certain, doubtful }

        var book: Book
        var score: Double
        var confidence: Confidence
    }

    static let certainScore = 0.74
    static let doubtfulScore = 0.5
    /// Chosen with a list of 484 real books: a new book is taken for another one three times less often than without
    /// it, and titles read with mistakes are still found.
    private static let strangerPenalty = 0.6
    /// Two different books closer than this cannot be told apart by what was read.
    private static let tieMargin = 0.03
    /// When a book already found in the photo is this much closer, the text is another piece of that book.
    private static let takenMargin = 0.1
    /// Titles with fewer letters show up by accident inside other books.
    private static let shortTitleLetters = 9

    private struct Candidate {
        let book: Book
        let titleWords: [String]
        let shortTitleWords: [String]
        /// What tells apart the volumes of a series, such as "Soteriology" or "2".
        let subtitleWords: [String]
        let authorWords: [String]
        let surnames: Set<String>
        /// Everything that may be written on this book.
        let knownWords: [String]

        var isShort: Bool { TitleMatcher.letters(shortTitleWords) < TitleMatcher.shortTitleLetters }

        init(_ book: Book) {
            self.book = book
            let title = TitleLabels.removed(from: CatalogueText.title(book.title))
            let author = CatalogueText.author(book.author)
            titleWords = TitleMatcher.words(title)
            let shortTitleWords = TitleMatcher.words(CatalogueText.shortTitle(title))
            self.shortTitleWords = shortTitleWords
            subtitleWords = titleWords.filter { !shortTitleWords.contains($0) }
            authorWords = TitleMatcher.words(author)
            surnames = TitleMatcher.surnames(author)
            knownWords = titleWords + authorWords + TitleMatcher.words(book.publisher)
        }
    }

    /// How well a book explains what was read.
    private struct Evaluation {
        var score = 0.0
        /// Whether there is enough evidence to accept the book without asking.
        var isConclusive = false
    }

    private let candidates: [Candidate]
    private static let stopWords: Set<String> = [
        "a", "o", "as", "os", "e", "de", "da", "do", "das", "dos", "em", "na", "no", "um", "uma", "para", "por", "com",
        "the", "of", "and", "to", "in", "an", "vol", "volume",
    ]

    init(_ books: [Book]) { candidates = books.map(Candidate.init) }

    /// Best catalogue match, or `nil` when nothing is similar enough. `excluding` holds books already matched
    /// in the same photo. `nearbyText` is what else was read on the book, and may include the author.
    func bestMatch(
        title: String, author: String = "", nearbyText: String = "", excluding: Set<String> = []
    ) -> Match? {
        let titleWords = Self.words(TitleLabels.removed(from: title))
        guard !titleWords.isEmpty else { return nil }
        let authorWords = Self.words(author), nearbyWords = Self.words(nearbyText)
        return best(excluding: excluding) {
            Self.evaluate(
                $0, titleWords: titleWords, authorWords: authorWords, surnames: Self.surnames(author),
                nearbyWords: nearbyWords)
        }
    }

    /// Same, but for loose text that mixes title, author and publisher, as read from a spine.
    func bestMatch(inText text: String, excluding: Set<String> = []) -> Match? {
        let words = Self.words(text)
        guard !words.isEmpty else { return nil }
        return best(excluding: excluding) { Self.evaluate($0, inWords: words) }
    }

    private func best(excluding: Set<String>, _ evaluate: (Candidate) -> Evaluation) -> Match? {
        let evaluated = candidates.map { (candidate: $0, evaluation: evaluate($0)) }
            .filter { $0.evaluation.score >= Self.doubtfulScore - Self.takenMargin }
        let available = evaluated.filter { !excluding.contains($0.candidate.book.id) }
        guard
            let best = available.max(by: { $0.evaluation.score < $1.evaluation.score }),
            best.evaluation.score >= Self.doubtfulScore
        else { return nil }
        let score = best.evaluation.score
        // Copies of the same book do not compete with each other.
        let rivals = evaluated.filter {
            $0.candidate.titleWords != best.candidate.titleWords
                || $0.candidate.authorWords != best.candidate.authorWords
        }
        let closestRival = rivals.map(\.evaluation.score).max() ?? 0
        guard closestRival <= score + Self.takenMargin else { return nil }
        let isCertain =
            score >= Self.certainScore && best.evaluation.isConclusive && closestRival < score - Self.tieMargin
        return Match(book: best.candidate.book, score: score, confidence: isCertain ? .certain : .doubtful)
    }

    /// How much of the title is in the text. Short titles need the author too, because they appear by accident.
    private static func evaluate(_ candidate: Candidate, inWords words: [String]) -> Evaluation {
        let total = letters(candidate.shortTitleWords)
        let present = candidate.shortTitleWords.reduce(0.0) { sum, word in
            sum + Double(word.count) * (words.map { likeness(word, $0) }.max() ?? 0)
        }
        let title = total == 0 ? 0 : present / Double(total)
        guard title > 0.4 else { return Evaluation() }
        let sharesAuthor = sharesAuthor(candidate, words: words)
        guard sharesAuthor || !isSingleShortWord(words, of: candidate) else { return Evaluation() }
        // Among titles that are entirely in the text, the longest one explains it best.
        let explained = Double(total) / Double(max(1, letters(words)))
        let base = title * (candidate.isShort && !sharesAuthor ? 0.62 : 0.8) + min(0.1, explained * 0.12)
        let score = min(1, base + (sharesAuthor ? 0.12 : 0)) * familiarity(of: words, to: candidate)
        return Evaluation(
            score: score + subtitleBonus(words, for: candidate), isConclusive: sharesAuthor || !candidate.isShort)
    }

    private static func evaluate(
        _ candidate: Candidate, titleWords: [String], authorWords: [String], surnames: Set<String>,
        nearbyWords: [String]
    ) -> Evaluation {
        let sharesAuthor = sharesAuthor(candidate, words: authorWords + nearbyWords, surnames: surnames)
        if sharesAuthor, let whole = completed(titleWords, from: candidate) {
            var evaluation = evaluate(
                candidate, titleWords: whole, authorWords: authorWords, surnames: surnames, nearbyWords: nearbyWords)
            // Part of the title was guessed, so the person is asked.
            evaluation.isConclusive = false
            return evaluation
        }
        let title =
            max(
                similarity(titleWords, candidate.titleWords),
                similarity(titleWords, candidate.shortTitleWords) * 0.98
            ) * familiarity(of: titleWords, to: candidate)
        guard title > 0.3 else { return Evaluation() }
        guard sharesAuthor || !isSingleShortWord(titleWords, of: candidate) else { return Evaluation() }
        var score = title + subtitleBonus(titleWords + nearbyWords, for: candidate)
        let canCompareAuthors = !(authorWords + nearbyWords).isEmpty && !candidate.authorWords.isEmpty
        if canCompareAuthors { score = max(0, min(1, title + (sharesAuthor ? 0.12 : -0.16)) + score - title) }
        // The same title by someone else may well be another book.
        let hasOtherAuthor = !authorWords.isEmpty && !candidate.authorWords.isEmpty && !sharesAuthor
        let isWholeTitle = titleWords == candidate.titleWords && letters(titleWords) > shortTitleLetters / 2
        return Evaluation(
            score: score, isConclusive: !hasOtherAuthor && (sharesAuthor || !candidate.isShort || isWholeTitle))
    }

    /// One surname is enough, because the spine rarely carries the full name. A first name is not: there are many
    /// books by a John.
    private static func sharesAuthor(
        _ candidate: Candidate, words: [String], surnames: Set<String> = []
    ) -> Bool {
        let shared = candidate.authorWords.filter { word in
            word.count > 2 && words.contains { isSameWord(word, $0) }
        }
        return shared.count > 1
            || shared.contains { word in
                candidate.surnames.contains(word) || surnames.contains { isSameWord(word, $0) }
            }
    }

    /// Something in front of a spine may cut its title: "O Herói Perdi" is "O Herói Perdido". The words before the
    /// cut have to be the same, in the same order. `nil` when the last word is not cut.
    private static func completed(_ words: [String], from candidate: Candidate) -> [String]? {
        let title = candidate.shortTitleWords
        guard words.count > 1, words.count <= title.count, let cut = words.last, cut.count > 1 else { return nil }
        let whole = title[words.count - 1]
        guard whole.count > cut.count, whole.hasPrefix(cut), !isSameWord(whole, cut),
            zip(words.dropLast(), title).allSatisfy({ isSameWord($0, $1) })
        else { return nil }
        return words.dropLast() + [whole]
    }

    /// "Vida" is a publisher before it is "Pão da Vida".
    private static func isSingleShortWord(_ words: [String], of candidate: Candidate) -> Bool {
        words.count == 1 && letters(words) < shortTitleLetters && candidate.shortTitleWords != words
    }

    /// Tells apart books of a series, whose titles start the same way.
    private static func subtitleBonus(_ words: [String], for candidate: Candidate) -> Double {
        func weight(_ word: String) -> Double { word.allSatisfy(\.isNumber) ? 4 : Double(word.count) }
        let extra = Set(words).filter { word in
            !(candidate.shortTitleWords + candidate.authorWords).contains { isSameWord(word, $0) }
        }
        let total = extra.reduce(0) { $0 + weight($1) }
        guard total > 0 else { return 0 }
        let found = extra.filter { word in candidate.subtitleWords.contains { isSameWord(word, $0) } }
        return 0.08 * found.reduce(0) { $0 + weight($1) } / total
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

    /// Last word of each name: "Philip Yancey, Paul Brand" → yancey, brand.
    private static func surnames(_ author: String) -> Set<String> {
        Set(author.split { ",;/&".contains($0) }.compactMap { words(String($0)).last { $0.count > 2 } })
    }

    private static func letters(_ words: [String]) -> Int { words.reduce(0) { $0 + $1.count } }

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

/// Words around a title that say which volume or edition it is. The spine and the catalogue rarely agree on them.
private enum TitleLabels {
    private static let patterns = [
        // "Livro Dois: O Filho de Netuno". At the end of a title it may be all that tells two volumes apart.
        #"^\s*(livro|volume|vol\.?|parte|book)\s+(\d+|[ivx]+|um|dois|três|quatro|cinco|seis|sete|oito|nove|dez"#
            + #"|one|two|three|four|five|six|seven)\s*[:.\-–]\s*"#,
        // "Coleção Harry Potter - 7 Volumes" and "Harry Potter: Série Completa".
        #"^\s*(box|cole[cç][aã]o)\s+"#,
        #"\s*[:\-–(]\s*(\d+ volumes|(s[eé]rie|saga|cole[cç][aã]o) completa|box)\)?\s*$"#,
    ]

    static func removed(from title: String) -> String {
        let clean = patterns.reduce(title) {
            $0.replacingOccurrences(of: $1, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return clean.trimmed.isEmpty ? title : clean.trimmed
    }
}

/// Catalogues such as Libib carry shop notes that are never printed on the book.
private enum CatalogueText {
    private static let editionNote = #"\((em )?portugu[^)]*\)?"#
    private static let unknownAuthors: Set<String> = [
        "unknown", "unknown author", "autor na capa", "varios", "varios autores", "na", "",
    ]

    static func title(_ title: String) -> String {
        let clean =
            title
            .replacingOccurrences(of: editionNote, with: "", options: [.regularExpression, .caseInsensitive]).trimmed
        return clean.isEmpty ? title : clean
    }

    /// Also cuts at a dash without a space on one side: "Hobbit- 7 Ed. 2013".
    static func shortTitle(_ title: String) -> String {
        let short = BookTitle.short(title)
        guard let dash = short.range(of: " -|- ", options: .regularExpression) else { return short }
        let result = String(short[..<dash.lowerBound]).trimmed
        return result.isEmpty ? short : result
    }

    static func author(_ author: String) -> String { unknownAuthors.contains(author.normalized) ? "" : author }
}
