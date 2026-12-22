import Foundation

/// A book found in a shelf photo, in reading order.
struct ShelfReading: Hashable {
    var book: Book
    var isLyingFlat = false
}

/// Where a new book probably belongs, and why.
struct PlacementSuggestion: Equatable {
    var shelf: ShelfID
    var reason: String
}

extension LibraryStore {
    /// Books with a confirmed spot on the shelf: standing ones from left to right, then the ones lying flat.
    func placedBooks(on shelf: ShelfID) -> [Book] {
        func sortKey(_ book: Book) -> (Int, Double) {
            (book.placement?.isLyingFlat == true ? 1 : 0, book.placement?.order ?? 0)
        }
        return books.filter { $0.placement?.shelf == shelf }.sorted { sortKey($0) < sortKey($1) }
    }

    func standingBooks(on shelf: ShelfID, excluding bookID: String? = nil) -> [Book] {
        placedBooks(on: shelf).filter { $0.placement?.isLyingFlat == false && $0.id != bookID }
    }

    /// Puts the book on the shelf, before the standing book at `index`, or at the right end when `nil`.
    func place(_ bookID: String, on shelf: ShelfID, at index: Int? = nil) {
        guard var book = book(bookID) else { return }
        let orders = standingBooks(on: shelf, excluding: bookID).compactMap { $0.placement?.order }
        book.placement = Placement(shelf: shelf, order: Self.order(at: index, among: orders))
        save(book)
        log("guardou \(book.title) \(shelf.locative)")
    }

    /// A number between the two neighbours, so nobody else has to move.
    static func order(at index: Int?, among orders: [Double]) -> Double {
        guard let index, index < orders.count else { return (orders.last ?? -1) + 1 }
        let next = orders[index]
        let previous = index > 0 ? orders[index - 1] : next - 2
        return (previous + next) / 2
    }

    /// Books registered on the shelf that did not show up in its photo.
    func booksMissing(from readings: [ShelfReading], on shelf: ShelfID) -> [Book] {
        let foundIDs = Set(readings.map(\.book.id))
        return placedBooks(on: shelf).filter { !foundIDs.contains($0.id) }
    }

    /// Makes the shelf match its photo. The books that did not show up stay beside their old neighbours, or lose
    /// their spot when `keepsMissing` is false.
    func confirm(_ shelf: ShelfID, with readings: [ShelfReading], photoID: String?, keepsMissing: Bool) {
        var readings = readings
        if keepsMissing {
            readings = Self.adding(booksMissing(from: readings, on: shelf), to: readings, from: placedBooks(on: shelf))
        } else {
            for var book in booksMissing(from: readings, on: shelf) {
                book.placement = nil
                save(book)
            }
        }
        for (index, reading) in readings.enumerated() {
            var book = reading.book
            book.placement = Placement(shelf: shelf, order: Double(index), isLyingFlat: reading.isLyingFlat)
            save(book)
        }

        var record = self.shelf(shelf)
        if let photoID {
            if let previous = record.photoID { deletePhoto(previous) }
            record.photoID = photoID
        }
        record.confirmedAt = Date()
        save(record)
        log("conferiu a prateleira \(shelf.rawValue), com \(counted(readings.count, "livro", "livros"))")
    }

    /// Puts each missing book after the one that was on its left before, or first when it had none.
    private static func adding(
        _ missing: [Book], to readings: [ShelfReading], from previous: [Book]
    ) -> [ShelfReading] {
        var result = readings
        for book in missing {
            let reading = ShelfReading(book: book, isLyingFlat: book.placement?.isLyingFlat == true)
            let formerLeft = previous.prefix { $0.id != book.id }.map(\.id)
            // The closest neighbour that is still on the shelf.
            let neighbour = formerLeft.reversed().lazy.compactMap { id in result.firstIndex { $0.book.id == id } }.first
            result.insert(reading, at: neighbour.map { $0 + 1 } ?? 0)
        }
        return result
    }

    /// Next to the same author, then the same subject, then wherever there is room.
    func suggestPlacement(for book: Book) -> PlacementSuggestion {
        let author = book.mainAuthor.normalized
        if !author.isEmpty,
            let shelf = mostCommonShelf(books.filter { $0.id != book.id && $0.mainAuthor.normalized == author })
        {
            return PlacementSuggestion(shelf: shelf, reason: "Junto dos outros livros de \(book.mainAuthor)")
        }
        if book.isAnglican, let shelf = mostCommonShelf(anglicanBooks.filter { $0.id != book.id }) {
            return PlacementSuggestion(shelf: shelf, reason: "Junto dos outros livros anglicanos")
        }
        if let shelf = book.suggestedPlacement?.shelf {
            return PlacementSuggestion(shelf: shelf, reason: "Perto de livros parecidos")
        }
        let layout = layout
        let emptiest = Bookcase.shelves
            .filter { $0 != Bookcase.classicComicsShelf }
            .min { layout[$0].bookCount < layout[$1].bookCount }
        return PlacementSuggestion(shelf: emptiest ?? Bookcase.shelves[0], reason: "Prateleira com mais espaço")
    }

    private func mostCommonShelf(_ books: [Book]) -> ShelfID? {
        let shelves = books.compactMap { $0.placement?.shelf ?? $0.suggestedPlacement?.shelf }.filter { !$0.isTop }
        return Dictionary(grouping: shelves, by: { $0 })
            .max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }?.key
    }
}
