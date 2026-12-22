import UIKit

/// One shelf: niche, board, books, comics and label.
final class ShelfLayer: CALayer {
    private enum Quality {
        static let far: CGFloat = 2.6
        static let near: CGFloat = 6
    }

    let shelfID: ShelfID
    private(set) var bookLayers: [String: SpineLayer] = [:]
    let comicsLayer = CALayer()

    private let niche = CAGradientLayer()
    private let board = CAGradientLayer()
    private let emptyOutline = CAShapeLayer()
    private let label = CALayer()

    private var content = BookcaseLayout.Shelf()
    private var items: [(book: Book, spine: BookcaseLayout.Spine)] = []
    /// Identifies what is drawn, to skip redraws and to discard images that arrive late.
    private var signature = 0
    private var farImage: CGImage?
    private var nearImage: CGImage?
    private var isNearImageRequested = false
    private var wantsNearImage = false

    init(_ shelfID: ShelfID) {
        self.shelfID = shelfID
        super.init()
        anchorPoint = .zero
        bounds = CGRect(origin: .zero, size: BookcaseWorld.shelfSize)
        setUpFurniture()
    }

    override init(layer: Any) {
        shelfID = (layer as? ShelfLayer)?.shelfID ?? ShelfID("")
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setUpFurniture() {
        let width = BookcaseLayout.shelfWidth, height = BookcaseLayout.shelfHeight
        func colors(_ hexes: String...) -> [CGColor] { hexes.map { UIColor(hex: $0).cgColor } }

        niche.frame = CGRect(x: 0, y: 0, width: width, height: height)
        niche.colors = colors("050506", "0E0E10", "131316")
        niche.locations = [0, 0.6, 1]

        board.frame = CGRect(x: 0, y: height, width: width, height: bounds.height - height)
        board.colors = colors("34343A", "232327", "1B1B1E", "0E0E10")
        board.locations = [0, 0.09, 0.7, 1]

        emptyOutline.path =
            UIBezierPath(
                roundedRect: CGRect(x: 20, y: 26, width: width - 40, height: 96), cornerRadius: 10
            ).cgPath
        emptyOutline.fillColor = nil
        emptyOutline.strokeColor = UIColor(hex: "3C3C43").cgColor
        emptyOutline.lineWidth = 1.5
        emptyOutline.lineDashPattern = [7, 5]

        comicsLayer.frame = niche.frame
        label.frame = CGRect(x: 0, y: height + 1, width: width, height: 16)
        label.opacity = 0
        for layer in [niche, board, emptyOutline, comicsLayer, label] { addSublayer(layer) }
    }

    // MARK: - Content

    func show(_ shelf: BookcaseLayout.Shelf, books: [String: Book]) {
        let newSignature = Self.signature(of: shelf, books: books)
        guard newSignature != signature else { return }
        signature = newSignature
        content = shelf
        items = shelf.spines.compactMap { spine in books[spine.bookID].map { ($0, spine) } }
        nearImage = nil
        isNearImageRequested = false

        bookLayers.values.forEach { $0.removeFromSuperlayer() }
        bookLayers = [:]
        for (book, spine) in items {
            let layer = SpineLayer()
            layer.place(spine)
            addSublayer(layer)
            bookLayers[book.id] = layer
        }
        addFlatBooks(shelf.flatBookIDs.compactMap { books[$0] })
        drawComics()
        drawLabel()
        emptyOutline.isHidden = !shelf.isEmpty
        drawFarImage()
        if wantsNearImage { setNearQuality(true) }
    }

    private static func signature(of shelf: BookcaseLayout.Shelf, books: [String: Book]) -> Int {
        var hasher = Hasher()
        hasher.combine(shelf.spines)
        hasher.combine(shelf.flatBookIDs)
        hasher.combine(shelf.isConfirmed)
        hasher.combine(shelf.monicaJovemIssues)
        hasher.combine(shelf.classicComicCount)
        for id in shelf.spines.map(\.bookID) + shelf.flatBookIDs {
            hasher.combine(books[id]?.updatedAt)
            hasher.combine(books[id].map(PhotoStore.shared.hasSpine))
        }
        return hasher.finalize()
    }

    /// Books on the right, one on top of the other. `books` goes from bottom to top.
    private func addFlatBooks(_ books: [Book]) {
        guard !books.isEmpty else { return }
        let widths = books.indices.map { 100 - CGFloat($0 * 5 % 13) }
        let natural = zip(books, widths).map { book, width in
            book.measuredProportion.map { min(34, max(6, CGFloat($0) * width)) } ?? 17
        }
        let scale = min(1, 120 / natural.reduce(0, +))
        var y = BookcaseLayout.shelfHeight
        for (index, book) in books.enumerated() {
            let width = widths[index], height = natural[index] * scale
            y -= height
            let layer = SpineLayer()
            layer.frame = CGRect(x: 258, y: y, width: width, height: height)
            addSublayer(layer)
            bookLayers[book.id] = layer
            BookcaseDrawing.render {
                UIImage.drawn(size: CGSize(width: width, height: height), scale: 6) { context in
                    let rect = CGRect(x: 0, y: 0, width: width, height: height - 0.3)
                    SpineRenderer().drawFlat(
                        book, in: rect, fontSize: min(8.5, height * 0.55), style: .shelf, context: context)
                }.cgImage
            } then: { image in
                CATransaction.withoutAnimation { layer.contents = image }
            }
        }
    }

    private func drawComics() {
        comicsLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        let issues = content.monicaJovemIssues, classicCount = content.classicComicCount
        guard !issues.isEmpty || classicCount > 0 else { return }
        let expected = signature
        BookcaseDrawing.render { () -> [(image: UIImage, frame: CGRect)] in
            var rows: [(UIImage, CGRect)] = []
            if !issues.isEmpty {
                let row = ComicSpineRenderer.monicaJovemRow(
                    issues: issues, spineWidth: min(6.4, 168 / CGFloat(issues.count)), height: 98, scale: 5)
                let origin = CGPoint(x: 358 - row.size.width, y: BookcaseLayout.shelfHeight - row.size.height)
                rows.append((row, CGRect(origin: origin, size: row.size)))
            }
            if classicCount > 0 {
                let row = ComicSpineRenderer.classicRow(count: classicCount, scale: 4)
                let origin = CGPoint(x: 4, y: BookcaseLayout.shelfHeight - row.size.height)
                rows.append((row, CGRect(origin: origin, size: row.size)))
            }
            return rows
        } then: { [weak self] rows in
            guard let self, self.signature == expected else { return }
            CATransaction.withoutAnimation {
                for (image, frame) in rows {
                    let layer = CALayer()
                    layer.contents = image.cgImage
                    layer.frame = frame
                    layer.minificationFilter = .trilinear
                    self.comicsLayer.addSublayer(layer)
                }
            }
        }
    }

    private var statusText: String {
        let books = counted(content.bookCount, "livro", "livros")
        if content.isEmpty { return content.isConfirmed ? "Vazia" : "Não fotografada" }
        if !content.monicaJovemIssues.isEmpty, content.bookCount == 0 { return "Mônica Jovem" }
        if content.bookCount == 0 { return counted(content.classicComicCount, "gibi", "gibis") }
        return content.isConfirmed ? books : "\(books), ordem provisória"
    }

    private func drawLabel() {
        let name = NSAttributedString(
            string: shelfID.rawValue,
            attributes: [.font: UIFont.systemFont(ofSize: 10.5, weight: .semibold), .foregroundColor: UIColor.white])
        let status = NSAttributedString(
            string: statusText,
            attributes: [.font: UIFont.systemFont(ofSize: 10.5), .foregroundColor: UIColor(hex: "A6A6AF")])
        label.contents =
            UIImage.drawn(size: label.bounds.size, scale: 5) { _ in
                name.draw(at: CGPoint(x: 6, y: 1.5))
                status.draw(at: CGPoint(x: self.label.bounds.width - 6 - status.size().width, y: 1.5))
            }.cgImage
    }

    func setLabelOpacity(_ opacity: Double) { label.opacity = Float(opacity) }

    // MARK: - Images

    private func drawFarImage() {
        let items = items, expected = signature
        BookcaseDrawing.render {
            items.isEmpty ? nil : SpineRenderer().row(items, scale: Quality.far).cgImage
        } then: { [weak self] image in
            guard let self, self.signature == expected else { return }
            self.farImage = image
            self.applyImage()
        }
    }

    /// Sharper images are drawn only for the shelves on screen, and released afterwards.
    func setNearQuality(_ isNear: Bool) {
        wantsNearImage = isNear
        guard isNear else {
            guard nearImage != nil else { return }
            nearImage = nil
            isNearImageRequested = false
            applyImage()
            return
        }
        guard nearImage == nil, !isNearImageRequested, !items.isEmpty else { return }
        isNearImageRequested = true
        let items = items, expected = signature
        BookcaseDrawing.render {
            SpineRenderer().row(items, scale: Quality.near).cgImage
        } then: { [weak self] image in
            guard let self, self.signature == expected else { return }
            guard self.wantsNearImage else {
                self.isNearImageRequested = false
                return
            }
            self.nearImage = image
            self.applyImage()
        }
    }

    private func applyImage() {
        let image = nearImage ?? farImage
        CATransaction.withoutAnimation {
            for (book, _) in items { bookLayers[book.id]?.contents = image }
        }
    }

    // MARK: - Interaction

    /// Book under a point of this layer. The whole height of the shelf counts, so short books are easy to touch.
    func bookID(at point: CGPoint) -> String? {
        guard point.y < BookcaseLayout.shelfHeight + 2 else { return nil }
        if let spine = content.spines.first(where: { point.x >= $0.x && point.x < $0.x + $0.width }) {
            return spine.bookID
        }
        return content.flatBookIDs.first {
            bookLayers[$0]?.frame.insetBy(dx: 0, dy: -0.5).contains(point) == true
        }
    }

    /// Raises the book under the finger and, less, its neighbours. `nil` puts everything back.
    func raiseBooks(around bookID: String?) {
        let center = bookID.flatMap { id in content.spines.firstIndex { $0.bookID == id } }
        for (index, spine) in content.spines.enumerated() {
            let distance = center.map { abs(index - $0) } ?? .max
            let lift: CGFloat = distance == 0 ? 14 : distance == 1 ? 6 : distance == 2 ? 2 : 0
            bookLayers[spine.bookID]?.raise(lift, priority: CGFloat(3 - min(3, distance)))
        }
    }
}
