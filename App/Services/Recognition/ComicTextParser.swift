import Foundation

/// Finds the magazine and the issue number on a comic cover.
enum ComicTextParser {
    /// Series that are easy to tell by name. Longer names come first because they contain the shorter ones.
    private static let knownSeries = [
        "Turma da Mônica Jovem", "Almanaque da Mônica", "Almanaque do Cebolinha", "Almanaque do Cascão",
        "Almanaque da Magali", "Almanaque do Chico Bento", "Turma da Mônica", "Chico Bento", "Cebolinha", "Cascão",
        "Magali", "Mônica", "Tio Patinhas", "Pato Donald", "Zé Carioca", "Mickey",
    ]

    static func comic(from lines: [TextLine]) -> RecognizedComic? {
        let text = lines.map(\.text).joined(separator: " ")
        guard !text.isEmpty else { return nil }
        let series = series(in: text)
        let numbered = labelledNumbers(in: text)
        let loose = looseNumbers(in: lines).filter { !numbered.contains($0) }
        let isMonicaJovem = series == MonicaJovem.series
        let candidates = (numbered + loose).filter { !isMonicaJovem || MonicaJovem.issues.contains($0) }
        let confidence: RecognitionConfidence =
            series == nil ? .low : !numbered.isEmpty ? .high : loose.count == 1 ? .medium : .low
        return RecognizedComic(
            series: series ?? "", number: candidates.first, alternatives: Array(candidates.dropFirst().prefix(3)),
            confidence: confidence)
    }

    private static func series(in text: String) -> String? {
        let words = TitleMatcher.words(text)
        return knownSeries.first { name in
            TitleMatcher.words(name).allSatisfy { word in words.contains { TitleMatcher.isSameWord(word, $0) } }
        }
    }

    /// Numbers that come after "Nº" or "Edição".
    private static func labelledNumbers(in text: String) -> [Int] {
        text.matches(of: /(?i)(?:n[º°o.]+|edi[cç][aã]o|#)\s*(\d{1,3})\b/).compactMap { Int($0.output.1) }.uniqued()
    }

    /// Lines that are only a number, the largest letters first.
    private static func looseNumbers(in lines: [TextLine]) -> [Int] {
        lines.filter { (1...3).contains($0.text.trimmed.count) }
            .sorted { $0.letterHeight > $1.letterHeight }
            .compactMap { Int($0.text.trimmed) }
            .filter { $0 > 0 }
            .uniqued()
    }
}

extension Sequence where Element: Hashable {
    /// Removes repetitions, keeping the first occurrence.
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
