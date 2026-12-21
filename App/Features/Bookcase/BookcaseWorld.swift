import CoreGraphics

/// Fixed measurements of the drawn bookcase, in its own coordinates. The piles on top have negative `y`.
enum BookcaseWorld {
    static let size = CGSize(width: 1508, height: 774)
    static let pileHeight: CGFloat = 132
    static let pileSize = CGSize(width: 180, height: pileHeight)
    static let shelfSize = CGSize(width: BookcaseLayout.shelfWidth, height: 152)
    static let shelfPitch = CGSize(width: 374, height: 152)
    static let firstShelfOrigin = CGPoint(x: 12, y: 14)
    static let center = CGPoint(x: 754, y: 336)

    static func frame(of shelf: ShelfID) -> CGRect {
        CGRect(
            x: firstShelfOrigin.x + CGFloat(shelf.moduleIndex) * shelfPitch.width,
            y: firstShelfOrigin.y + CGFloat(max(shelf.level, 1) - 1) * shelfPitch.height,
            width: shelfSize.width, height: shelfSize.height)
    }

    static func pileOrigin(_ index: Int) -> CGPoint { CGPoint(x: 10 + CGFloat(index) * 187, y: -pileHeight) }

    static func shelf(at point: CGPoint) -> ShelfID? {
        let column = Int(((point.x - firstShelfOrigin.x) / shelfPitch.width).rounded(.down))
        let row = Int(((point.y - firstShelfOrigin.y) / shelfPitch.height).rounded(.down)) + 1
        guard Bookcase.modules.indices.contains(column), Bookcase.levels.contains(row) else { return nil }
        return ShelfID(module: Bookcase.modules[column], level: row)
    }

    static func top(at point: CGPoint) -> ShelfID? {
        guard (-pileHeight..<0).contains(point.y) else { return nil }
        let column = min(Bookcase.tops.count - 1, max(0, Int(point.x / (size.width / CGFloat(Bookcase.tops.count)))))
        return Bookcase.tops[column]
    }
}
