import UIKit

/// Result of photographing a whole shelf: each spine and the book it seems to be.
struct ShelfScan: Identifiable {
    struct Item: Identifiable, Equatable {
        enum Status: Equatable {
            /// Recognized without doubt, or confirmed by the user.
            case matched(Book)
            /// Needs a yes or a no.
            case doubtful(Book)
            case unknown
        }

        let id: Int
        fileprivate(set) var spine: RecognizedSpine
        var status: Status
        /// Cover of a book found on the internet, kept only if the shelf is saved.
        fileprivate(set) var cover: UIImage?

        var matchedBook: Book? {
            guard case .matched(let book) = status else { return nil }
            return book
        }
        var needsReview: Bool { matchedBook == nil }
        /// What could be read, to show while the book is unknown.
        var readText: String { spine.title.isEmpty ? spine.transcript : spine.title }
    }

    let id = UUID()
    let shelf: ShelfID
    let photo: UIImage
    private(set) var items: [Item]

    /// Matches every spine with the library. The surest spines choose first, and each book is used only once.
    init(shelf: ShelfID, photo: UIImage, spines: [RecognizedSpine], library: [Book]) {
        self.shelf = shelf
        self.photo = photo
        items = spines.enumerated().map { Item(id: $0.offset, spine: $0.element, status: .unknown) }
        let matcher = TitleMatcher(library)
        var used = Set<String>()
        var pending = items.indices.filter { spines[$0].isLegible }
        while !pending.isEmpty {
            let matches = pending.compactMap { index in
                ([spines[index]] + spines[index].alternatives)
                    .compactMap { reading in
                        matcher.bestMatch(for: reading.asBook, excluding: used)
                            .map { (index: index, reading: reading, match: $0) }
                    }
                    .max { $0.match.score < $1.match.score }
            }
            guard let surest = matches.map(\.match.score).max() else { break }
            // Spines that kept their first choice can be settled in the same round.
            for (index, reading, match) in matches.sorted(by: { $0.match.score > $1.match.score })
            where !used.contains(match.book.id) {
                guard match.score >= surest * 0.6 else { continue }
                items[index].spine = reading
                items[index].status = match.confidence == .certain ? .matched(match.book) : .doubtful(match.book)
                used.insert(match.book.id)
                pending.removeAll { $0 == index }
            }
        }
    }

    /// The phone read the photo by itself, because Claude was out of reach or not set up.
    var isApproximate: Bool { items.contains(where: \.spine.isApproximate) }
    var matchedCount: Int { items.count { !$0.needsReview } }
    var firstToReview: Item? { items.first(where: \.needsReview) }
    var reviewCount: Int { items.count(where: \.needsReview) }

    mutating func confirm(_ book: Book, cover: UIImage? = nil, for itemID: Int) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        // The same book cannot be in two places.
        for other in items.indices where items[other].matchedBook?.id == book.id { items[other].status = .unknown }
        items[index].status = .matched(book)
        items[index].cover = cover
    }

    func cover(of bookID: String) -> UIImage? { items.first { $0.matchedBook?.id == bookID }?.cover }

    mutating func remove(_ itemID: Int) { items.removeAll { $0.id == itemID } }

    /// Cut of the photo with one spine, turned so it can be read.
    func image(of item: Item) -> UIImage? {
        guard
            let crop = item.spine.straightened(from: photo) ?? cropWithMargin(of: item), let image = crop.cgImage
        else { return nil }
        guard crop.size.height > crop.size.width else { return crop }
        return UIImage(
            cgImage: image, scale: 1, orientation: item.spine.direction == .topToBottom ? .left : .right)
    }

    private func cropWithMargin(of item: Item) -> UIImage? {
        let size = photo.pixelSize
        return photo.cropped(
            to: item.spine.box.scaled(to: size).insetBy(dx: -size.width * 0.004, dy: -size.height * 0.01))
    }

    /// Real spine of each matched book, standing up. Leaves out the ones with something in front.
    func spinePhotos() async -> [String: UIImage] {
        await Task.detached(priority: .userInitiated) {
            var photos: [String: UIImage] = [:]
            for item in items {
                if let book = item.matchedBook { photos[book.id] = item.spine.standing(from: photo) }
            }
            return photos
        }.value
    }

    /// Matched books in shelf order, with the measurements and colours seen in the photo.
    var readings: [ShelfReading] {
        items.compactMap { item in
            guard var book = item.matchedBook else { return nil }
            let size = item.spine.size(in: photo)
            if !item.spine.isLyingFlat, let tallest = standingSpines.map({ $0.size(in: photo).height }).max() {
                book.measuredThickness = size.width / occupiedWidth
                book.measuredHeight = min(1, size.height / tallest)
            }
            // A hidden spine measures wrong, and must not distort a photo taken before.
            if !item.spine.isCovered || book.spinePhotoID == nil {
                book.measuredProportion = item.spine.proportion(in: photo) ?? book.measuredProportion
            }
            if book.spinePhotoID == nil, let crop = cropForColors(of: item) {
                book.spineColors = SpinePalette.colors(from: crop)
            }
            return ShelfReading(book: book, isLyingFlat: item.spine.isLyingFlat)
        }
    }

    private var standingSpines: [RecognizedSpine] { items.map(\.spine).filter { !$0.isLyingFlat } }

    /// Width of the part of the shelf that has standing books, in pixels.
    private var occupiedWidth: CGFloat {
        let boxes = standingSpines.map(\.box)
        guard let left = boxes.map(\.minX).min(), let right = boxes.map(\.maxX).max(), right > left else {
            return photo.pixelSize.width
        }
        return (right - left) * photo.pixelSize.width
    }

    /// Only the spine, because the box around a leaning one also shows its neighbours.
    private func cropForColors(of item: Item) -> UIImage? {
        guard let spine = item.spine.straightened(from: photo) else {
            return photo.cropped(to: item.spine.box.scaled(to: photo.pixelSize))
        }
        guard item.spine.isCovered, !item.spine.isLyingFlat else { return spine }
        // What hides a standing book usually stands on the shelf too, in front of its lower part.
        let size = spine.pixelSize
        return spine.cropped(to: CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.6))
    }
}

extension CGRect {
    /// From parts of a photo to pixels.
    fileprivate func scaled(to size: CGSize) -> CGRect {
        CGRect(x: minX * size.width, y: minY * size.height, width: width * size.width, height: height * size.height)
    }
}

extension RecognizedSpine {
    var asBook: RecognizedBook {
        RecognizedBook(title: title, author: author, publisher: publisher, transcript: transcript)
    }
}
