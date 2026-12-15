import Foundation

enum StableHash {
    /// FNV-1a. O hashValue do Swift muda a cada execução, este não.
    static func of(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }
}

enum TextTools {
    /// Minúsculas, sem acento.
    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
    }

    static func tokens(_ text: String) -> [String] {
        fold(text)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count >= 3 }
    }

    /// Chave para juntar editoras escritas de jeitos diferentes.
    static func publisherKey(_ name: String) -> String {
        var words = fold(name).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let noise: Set<String> = ["editora", "edicoes", "editorial", "ed", "ltda", "sa", "livros", "grupo"]
        let kept = words.filter { !noise.contains($0) }
        if !kept.isEmpty { words = kept }
        return words.joined(separator: " ")
    }

    /// Entre as grafias de uma editora, a mais apresentável.
    static func bestPublisherName(_ variants: [String: Int]) -> String {
        func score(_ name: String, _ count: Int) -> Double {
            var value = Double(count)
            if name == name.uppercased() { value -= 0.6 }
            if name == name.lowercased() { value -= 0.6 }
            if name != fold(name) && name.lowercased() != fold(name) { value += 0.3 }
            return value
        }
        return variants.max { score($0.key, $0.value) < score($1.key, $1.value) }?.key ?? ""
    }
}

enum ISBN {
    static func clean(_ raw: String) -> String {
        raw.uppercased().filter { $0.isNumber || $0 == "X" }
    }

    static func isValid13(_ code: String) -> Bool {
        let digits = code.compactMap(\.wholeNumberValue)
        guard code.count == 13, digits.count == 13 else { return false }
        let sum = digits.enumerated().reduce(0) { $0 + $1.element * ($1.offset.isMultiple(of: 2) ? 1 : 3) }
        return sum % 10 == 0
    }

    static func isValid10(_ code: String) -> Bool {
        guard code.count == 10 else { return false }
        var sum = 0
        for (index, char) in code.enumerated() {
            let value: Int
            if char == "X" && index == 9 {
                value = 10
            } else if let digit = char.wholeNumberValue {
                value = digit
            } else {
                return false
            }
            sum += value * (10 - index)
        }
        return sum % 11 == 0
    }

    static func isValid(_ raw: String) -> Bool {
        let code = clean(raw)
        return isValid13(code) || isValid10(code)
    }
}

struct BookMatch: Identifiable {
    var book: Book
    var score: Double
    var id: UUID { book.uid }
}

/// Casa um texto lido (OCR, IA ou digitado) com os livros do acervo.
enum Matcher {
    static func score(queryTokens: Set<String>, title: String, author: String) -> Double {
        let titleTokens = Set(TextTools.tokens(title))
        guard !titleTokens.isEmpty, !queryTokens.isEmpty else { return 0 }
        let hits = titleTokens.intersection(queryTokens).count
        var value = Double(hits) / Double(titleTokens.count)
        let authorTokens = Set(TextTools.tokens(author))
        if !authorTokens.isEmpty {
            let authorHits = authorTokens.intersection(queryTokens).count
            value += 0.3 * Double(authorHits) / Double(authorTokens.count)
        }
        return value
    }

    static func best(for text: String, in books: [Book], limit: Int = 5) -> [BookMatch] {
        let query = Set(TextTools.tokens(text))
        return books
            .map { BookMatch(book: $0, score: score(queryTokens: query, title: $0.title, author: $0.author)) }
            .filter { $0.score >= 0.34 }
            .sorted { $0.score > $1.score }
            .prefix(limit)
            .map { $0 }
    }
}
