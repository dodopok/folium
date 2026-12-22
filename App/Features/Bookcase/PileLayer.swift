import UIKit

/// A pile of books lying flat on top of the bookcase.
final class PileLayer: CALayer {
    private let index: Int
    private(set) var bookLayers: [String: SpineLayer] = [:]
    private var signature = 0

    init(index: Int) {
        self.index = index
        super.init()
        anchorPoint = .zero
        position = BookcaseWorld.pileOrigin(index)
        bounds = CGRect(origin: .zero, size: BookcaseWorld.pileSize)
    }

    override init(layer: Any) {
        index = 0
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// `books` goes from bottom to top.
    func show(_ books: [Book]) {
        var hasher = Hasher()
        for book in books {
            hasher.combine(book.id)
            hasher.combine(book.updatedAt)
            hasher.combine(PhotoStore.shared.hasSpine(of: book))
        }
        let newSignature = hasher.finalize()
        guard newSignature != signature else { return }
        signature = newSignature
        bookLayers.values.forEach { $0.removeFromSuperlayer() }
        bookLayers = [:]
        guard !books.isEmpty else { return }

        let size = bounds.size
        let maximumHeight: CGFloat = 104 + CGFloat(stableHash(index, salt: 21) % 26)
        let thickness = min(12, maximumHeight / CGFloat(books.count))
        let items = books.enumerated().map { position, book -> (book: Book, rect: CGRect) in
            let width = 122 + CGFloat(stableHash(book.artSeed, salt: 12) % 34)
            let shift = CGFloat(stableHash(book.artSeed, salt: 13) % 17) - 8
            let y = size.height - thickness * CGFloat(position + 1)
            return (book, CGRect(x: (size.width - width) / 2 + shift, y: y, width: width, height: thickness))
        }
        for (book, rect) in items {
            let layer = SpineLayer()
            layer.frame = rect
            layer.contentsRect = CGRect(
                x: rect.minX / size.width, y: rect.minY / size.height,
                width: rect.width / size.width, height: rect.height / size.height)
            addSublayer(layer)
            bookLayers[book.id] = layer
        }
        BookcaseDrawing.render {
            UIImage.drawn(size: size, scale: 4) { context in
                for (book, rect) in items {
                    SpineRenderer().drawFlat(
                        book, in: rect.insetBy(dx: 0, dy: 0.15), fontSize: min(8.6, thickness * 0.72), style: .pile,
                        context: context)
                }
            }.cgImage
        } then: { [weak self] image in
            guard let self, self.signature == newSignature else { return }
            CATransaction.withoutAnimation { self.bookLayers.values.forEach { $0.contents = image } }
        }
    }

    /// Book under a point of the bookcase world.
    func bookID(atWorldPoint point: CGPoint) -> String? {
        let local = CGPoint(x: point.x - position.x, y: point.y - position.y)
        guard bounds.contains(local) else { return nil }
        return bookLayers.first { $0.value.frame.insetBy(dx: 0, dy: -0.3).contains(local) }?.key
    }
}
