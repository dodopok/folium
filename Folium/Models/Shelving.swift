import Foundation

struct ShelfRef: Hashable, Identifiable {
    var module: Int
    var shelf: Int
    var id: String { "\(module)-\(shelf)" }

    var label: String { "Estante \(Shelving.letter(module)) · \(Shelving.shelfName(shelf))" }
}

/// Regras de endereço: estante, prateleira e posição a partir da esquerda.
enum Shelving {
    static func letter(_ module: Int) -> String {
        let clamped = max(0, min(25, module))
        return String(UnicodeScalar(UInt8(65 + clamped)))
    }

    static func shelfName(_ shelf: Int) -> String {
        shelf == 0 ? "Topo" : "Prateleira \(shelf)"
    }

    static func books(_ all: [Book], in ref: ShelfRef) -> [Book] {
        all.filter { $0.module == ref.module && $0.shelf == ref.shelf }
            .sorted { $0.position < $1.position }
    }

    static func place(_ book: Book, at ref: ShelfRef, lying: Bool, among all: [Book]) {
        let last = all
            .filter { $0.module == ref.module && $0.shelf == ref.shelf && $0.uid != book.uid }
            .map(\.position)
            .max() ?? -1
        book.module = ref.module
        book.shelf = ref.shelf
        book.position = last + 1
        book.lying = lying
        book.lastSeenAt = Date()
    }

    /// Volta para a caixa sem perder nenhum dado.
    static func unplace(_ book: Book) {
        book.module = -1
        book.shelf = 0
        book.position = 0
        book.lying = false
    }

    /// Posição do livro contando da esquerda, começando em 1.
    static func ordinal(of book: Book, among all: [Book]) -> Int {
        let row = books(all, in: ShelfRef(module: book.module, shelf: book.shelf))
        return (row.firstIndex { $0.uid == book.uid } ?? 0) + 1
    }

    /// Troca o livro de lugar com o vizinho.
    static func nudge(_ book: Book, by delta: Int, among all: [Book]) {
        var row = books(all, in: ShelfRef(module: book.module, shelf: book.shelf))
        guard let index = row.firstIndex(where: { $0.uid == book.uid }) else { return }
        let target = index + delta
        guard row.indices.contains(target) else { return }
        row.swapAt(index, target)
        for (i, item) in row.enumerated() { item.position = i }
    }
}
