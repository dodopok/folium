import Foundation

extension String {
    private static let separators = CharacterSet.alphanumerics.inverted

    /// Lowercased, without accents or punctuation. This is how titles are compared everywhere.
    var normalized: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
            .components(separatedBy: Self.separators)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    var capitalizingFirstLetter: String { prefix(1).uppercased() + dropFirst() }
    var lowercasingFirstLetter: String { prefix(1).lowercased() + dropFirst() }
}

/// "1 livro", "3 livros".
func counted(_ count: Int, _ singular: String, _ plural: String) -> String {
    "\(count) \(count == 1 ? singular : plural)"
}
