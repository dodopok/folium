import Foundation

/// A spot in the physical bookcase: module A–D and level 1–5, or level 0 for the pile on top of a module.
struct ShelfID: RawRepresentable, Hashable, Codable, Comparable {
    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }
    init(_ rawValue: String) { self.rawValue = rawValue }
    init(module: String, level: Int) { rawValue = "\(module)\(level)" }

    var module: String { String(rawValue.prefix(1)) }
    var level: Int { rawValue.last?.wholeNumberValue ?? 0 }
    var isTop: Bool { level == 0 }

    var moduleIndex: Int { Bookcase.modules.firstIndex(of: module) ?? 0 }

    static func < (lhs: ShelfID, rhs: ShelfID) -> Bool { lhs.rawValue < rhs.rawValue }
}

// MARK: - Copy

extension ShelfID {
    /// "Módulo B, 4ª prateleira".
    var fullName: String {
        isTop ? "Em cima do módulo \(module)" : "Módulo \(module), \(level)ª prateleira"
    }

    /// "B4", or "Em cima" for the piles.
    var shortName: String { isTop ? "Em cima" : rawValue }

    /// "na B4", to complete sentences such as "guardou o livro na B4".
    var locative: String { isTop ? "em cima do módulo \(module)" : "na \(rawValue)" }
}

/// The real bookcase: four modules with five shelves each, plus the piles on top.
enum Bookcase {
    static let modules = ["A", "B", "C", "D"]
    static let levels = 1...5
    static let shelves: [ShelfID] = modules.flatMap { module in levels.map { ShelfID(module: module, level: $0) } }
    static let tops: [ShelfID] = modules.map { ShelfID(module: $0, level: 0) }

    /// Shelves with a fixed role in this house.
    static let monicaJovemShelf = ShelfID("A4")
    static let classicComicsShelf = ShelfID("A5")
}
