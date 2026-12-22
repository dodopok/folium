import CoreGraphics

/// Where every spine is drawn. A confirmed shelf shows what its photo showed; the others show a provisional
/// arrangement of the books that do not have a confirmed spot yet, and what is left goes to the piles on top.
struct BookcaseLayout {
    static let shelfWidth: CGFloat = 362
    static let shelfHeight: CGFloat = 134
    static let pileCount = 8

    struct Spine: Hashable {
        var bookID: String
        var x: CGFloat
        var width: CGFloat
        var height: CGFloat
        /// The last book of a loose shelf leans on its neighbour.
        var isLeaning = false
    }

    struct Shelf {
        var spines: [Spine] = []
        /// Books lying flat on the right, from bottom to top.
        var flatBookIDs: [String] = []
        var isConfirmed = false
        var monicaJovemIssues: [Int] = []
        var classicComicCount = 0

        var bookCount: Int { spines.count + flatBookIDs.count }
        var isEmpty: Bool { bookCount == 0 && monicaJovemIssues.isEmpty && classicComicCount == 0 }
    }

    private(set) var shelves: [ShelfID: Shelf] = [:]
    /// Piles on top of the bookcase, two per module, each from bottom to top.
    private(set) var piles: [[String]] = Array(repeating: [], count: pileCount)
    private var shelfByBook: [String: ShelfID] = [:]

    init(books: [Book], confirmedShelves: Set<ShelfID>, comics: [Comic]) {
        let placed = Dictionary(grouping: books.filter(\.isPlaced)) { $0.placement!.shelf }
        let loose = books.filter { !$0.isPlaced }
        let provisional = Dictionary(
            grouping: loose.filter { Self.canSuggest($0, confirmedShelves: confirmedShelves) }
        ) { $0.suggestedPlacement!.shelf }

        for shelfID in Bookcase.shelves {
            let isConfirmed = confirmedShelves.contains(shelfID)
            var shelf = Self.arrange(
                placed: (placed[shelfID] ?? []).sorted { $0.placement!.order < $1.placement!.order },
                provisional: (provisional[shelfID] ?? []).sorted {
                    $0.suggestedPlacement!.order < $1.suggestedPlacement!.order
                },
                shelfID: shelfID,
                isConfirmed: isConfirmed,
                comics: comics
            )
            shelf.isConfirmed = isConfirmed
            shelves[shelfID] = shelf
            for id in shelf.spines.map(\.bookID) + shelf.flatBookIDs { shelfByBook[id] = shelfID }
        }

        for top in Bookcase.tops {
            let books = (placed[top] ?? []).sorted { $0.placement!.order < $1.placement!.order }
            for (index, book) in books.enumerated() {
                piles[top.moduleIndex * 2 + index % 2].append(book.id)
                shelfByBook[book.id] = top
            }
        }
        for book in loose where !Self.canSuggest(book, confirmedShelves: confirmedShelves) {
            let shortest = piles.indices.min { piles[$0].count < piles[$1].count } ?? 0
            piles[shortest].append(book.id)
            shelfByBook[book.id] = Bookcase.tops[shortest / 2]
        }
    }

    subscript(_ shelf: ShelfID) -> Shelf { shelves[shelf] ?? Shelf() }

    /// Shelf where the book is drawn right now, confirmed or provisional.
    func shelf(of bookID: String) -> ShelfID { shelfByBook[bookID] ?? Bookcase.tops[0] }

    /// Sentence that tells where to look: "3º da esquerda para a direita".
    func positionDescription(of bookID: String) -> String {
        let shelfID = shelf(of: bookID)
        guard !shelfID.isTop else { return "Na pilha em cima da estante" }
        let spines = self[shelfID].spines
        guard let index = spines.firstIndex(where: { $0.bookID == bookID }) else { return "Deitado, à direita" }
        let isCloserToLeft = index <= spines.count / 2
        return isCloserToLeft
            ? "\(index + 1)º da esquerda para a direita"
            : "\(spines.count - index)º da direita para a esquerda"
    }

    /// Provisional books never enter a shelf that was already checked.
    private static func canSuggest(_ book: Book, confirmedShelves: Set<ShelfID>) -> Bool {
        guard let shelf = book.suggestedPlacement?.shelf else { return false }
        return !confirmedShelves.contains(shelf)
    }
}

// MARK: - Arranging one shelf

extension BookcaseLayout {
    /// Shelves that hold few and thick volumes.
    private static let thickVolumeShelves: Set<ShelfID> = [ShelfID("B4"), ShelfID("B5"), ShelfID("C5")]
    /// Shelves with uniform sets, such as the Summa.
    private static let uniformHeightShelves: Set<ShelfID> = [ShelfID("B5"), ShelfID("C5")]
    /// How many provisional books lie flat, following the photo of the real bookcase.
    private static let provisionalFlatBooks: [ShelfID: Int] = [
        ShelfID("A2"): 3, ShelfID("B2"): 3, ShelfID("B3"): 3, ShelfID("D3"): 3, ShelfID("C3"): 2,
    ]
    private static let leaningShelves: Set<ShelfID> = [ShelfID("A1"), ShelfID("B1"), ShelfID("C4"), ShelfID("D2")]

    private static let flatPileWidth: CGFloat = 108
    private static let monicaJovemWidth: CGFloat = 176
    private static let leaningGap: CGFloat = 24
    private static let tallestSpine: CGFloat = 126
    /// Boxed sets can show their front instead of a spine.
    private static let widestSpine: CGFloat = 90

    private static func arrange(
        placed: [Book], provisional: [Book], shelfID: ShelfID, isConfirmed: Bool, comics: [Comic]
    ) -> Shelf {
        var shelf = Shelf()
        if shelfID == Bookcase.monicaJovemShelf {
            shelf.monicaJovemIssues = comics.filter(\.isMonicaJovem).map(\.number).sorted()
        }
        if shelfID == Bookcase.classicComicsShelf {
            shelf.classicComicCount = comics.count { !$0.isMonicaJovem }
        }

        var standing = placed.filter { !$0.placement!.isLyingFlat } + provisional
        var flat = placed.filter { $0.placement!.isLyingFlat }
        if !isConfirmed, let count = provisionalFlatBooks[shelfID], provisional.count > count + 6 {
            flat += standing.suffix(count)
            standing.removeLast(count)
        }
        shelf.flatBookIDs = flat.map(\.id)

        let leans = leaningShelves.contains(shelfID) && standing.count > 5
        let reserved =
            (flat.isEmpty ? 0 : flatPileWidth)
            + (shelf.monicaJovemIssues.isEmpty ? 0 : monicaJovemWidth)
            + (leans ? leaningGap : 0) + 8
        shelf.spines = arrangeSpines(
            standing, shelfID: shelfID, availableWidth: shelfWidth - reserved, isConfirmed: isConfirmed, leans: leans
        )
        return shelf
    }

    private static func arrangeSpines(
        _ books: [Book], shelfID: ShelfID, availableWidth: CGFloat, isConfirmed: Bool, leans: Bool
    ) -> [Spine] {
        guard !books.isEmpty else { return [] }
        let widths = fittedWidths(books, shelfID: shelfID, availableWidth: availableWidth, isConfirmed: isConfirmed)
        var x: CGFloat = 0
        return books.enumerated().map { index, book in
            defer { x += widths[index] }
            let isLeaning = leans && index == books.count - 1
            return Spine(
                bookID: book.id,
                x: isLeaning ? x + 15.5 : x,
                width: widths[index],
                height: spineHeight(book, shelfID: shelfID, isConfirmed: isConfirmed),
                isLeaning: isLeaning
            )
        }
    }

    /// Scales the natural thickness of the books so they fill the shelf without looking inflated.
    private static func fittedWidths(
        _ books: [Book], shelfID: ShelfID, availableWidth: CGFloat, isConfirmed: Bool
    ) -> [CGFloat] {
        let natural = books.map { book -> CGFloat in
            if let proportion = book.measuredProportion {
                let height = spineHeight(book, shelfID: shelfID, isConfirmed: isConfirmed)
                return min(widestSpine, CGFloat(proportion) * height)
            }
            if isConfirmed, let thickness = book.measuredThickness {
                return min(60, max(5, CGFloat(thickness) * shelfWidth))
            }
            return CGFloat(10 + stableHash(book.artSeed, salt: 1) % 11)
        }
        // Real spines would look inflated, so a shelf that has them may end before the right side.
        let hasRealSpines = books.contains { $0.measuredProportion != nil }
        let maximumScale: CGFloat = hasRealSpines ? 1.15 : thickVolumeShelves.contains(shelfID) ? 2.1 : 1.6
        let scale = min(availableWidth / natural.reduce(0, +), maximumScale)
        let widths = natural.map { max(8, $0 * scale) }
        let total = widths.reduce(0, +)
        return total > availableWidth ? widths.map { $0 * availableWidth / total } : widths
    }

    private static func spineHeight(_ book: Book, shelfID: ShelfID, isConfirmed: Bool) -> CGFloat {
        if isConfirmed, let measured = book.measuredHeight {
            return min(tallestSpine, 80 + 42 * CGFloat(min(1, max(0, measured))))
        }
        let variation = stableHash(book.artSeed, salt: 2)
        if uniformHeightShelves.contains(shelfID) { return 112 + CGFloat(variation % 5) }
        if thickVolumeShelves.contains(shelfID) { return 106 + CGFloat(variation % 16) }
        return 92 + CGFloat(variation % 31)
    }
}
