import Foundation

/// Why a book is special to this family.
struct Rarity: Codable, Hashable {
    enum Reason: String, Codable, CaseIterable, Identifiable {
        case outOfPrint, hardToFind, scarceEdition, dedication, gift

        var id: String { rawValue }

        var label: String {
            switch self {
            case .outOfPrint: "Esgotado"
            case .hardToFind: "Difícil de achar"
            case .scarceEdition: "Edição difícil"
            case .dedication: "Dedicatória"
            case .gift: "Presente"
            }
        }

        /// Reasons that are about a person, not about the market.
        var isPersonal: Bool { self == .dedication || self == .gift }
    }

    var reasons: Set<Reason> = []
    var note = ""
    /// Photo of the dedication.
    var photoID: String?

    var isPersonal: Bool { reasons.contains(where: \.isPersonal) }

    /// "Esgotado, difícil de achar".
    var summary: String {
        let text = Reason.allCases.filter(reasons.contains).map { $0.label.lowercased() }.joined(separator: ", ")
        return text.isEmpty ? "Motivo não informado" : text.capitalizingFirstLetter
    }

    mutating func toggle(_ reason: Reason) {
        if reasons.remove(reason) == nil { reasons.insert(reason) }
    }
}
