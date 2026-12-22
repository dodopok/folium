import UIKit

/// Draws book spines, standing or lying flat, and rows of them. The real spine is used when there is a photo of it.
struct SpineRenderer {
    var photos = PhotoStore.shared

    // MARK: - Standing

    func drawStanding(_ book: Book, in rect: CGRect, context: CGContext) {
        if let photo = photo(of: book, length: rect.height, context: context) {
            withClippedBook(rect, context: context) {
                draw(photo, of: book, in: rect, context: context)
                withFaintShade(context) { ArtDrawing.shadeHorizontally(context, rect) }
            }
            return
        }
        let look = BookAppearance(book)
        // Some spines repeat a piece of the cover, like many real ones do.
        let artHeight = look.variant < 4 && rect.width > 11 && book.hasCover ? (rect.height * 0.3).rounded() : 0
        let ornament = artHeight > 0 ? .none : look.ornament

        withClippedBook(rect, context: context) {
            UIColor(hex: look.background).setFill()
            context.fill(rect)
            if artHeight > 0 { drawCoverArt(book, height: artHeight, in: rect, context: context) }
            draw(ornament, look: look, in: rect, context: context)

            let hasMark = rect.width >= 10.5
            let topInset = artHeight + (ornament == .headerBand ? 11 : ornament == .thinRules ? 9 : 6)
            let bottomInset: CGFloat = hasMark ? 14 : 5
            let textRect = CGRect(
                x: rect.minX, y: rect.minY + topInset, width: rect.width, height: rect.height - topInset - bottomInset)
            drawTitle(look, in: textRect, context: context)
            if hasMark { draw(look.mark, color: markColor(look, ornament: ornament), in: rect) }
            ArtDrawing.shadeHorizontally(context, rect)
        }
    }

    private func drawCoverArt(_ book: Book, height: CGFloat, in rect: CGRect, context: CGContext) {
        guard let cover = photos.cover(of: book, pixels: 360) else { return }
        let width = rect.width * 2.1
        context.saveGState()
        context.clip(to: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: height))
        cover.draw(
            in: CGRect(
                x: rect.minX - width * 0.26, y: rect.minY - width * 0.42,
                width: width, height: width * cover.size.height / cover.size.width))
        context.restoreGState()
    }

    private func draw(
        _ ornament: BookAppearance.SpineOrnament, look: BookAppearance, in rect: CGRect, context: CGContext
    ) {
        func fillBand(y: CGFloat, height: CGFloat) {
            context.fill(CGRect(x: rect.minX, y: y, width: rect.width, height: height))
        }
        switch ornament {
        case .none:
            break
        case .footerBand:
            UIColor(hex: look.accent).setFill()
            fillBand(y: rect.maxY - rect.height * 0.13, height: rect.height * 0.13)
        case .thinRules:
            UIColor(hex: look.foreground).setFill()
            fillBand(y: rect.minY + rect.height * 0.05, height: 0.8)
            fillBand(y: rect.maxY - rect.height * 0.05 - 0.8, height: 0.8)
        case .headerBand:
            UIColor(hex: look.accent).setFill()
            fillBand(y: rect.minY, height: rect.height * 0.07)
        }
    }

    private func markColor(_ look: BookAppearance, ornament: BookAppearance.SpineOrnament) -> UIColor {
        guard ornament == .footerBand else { return UIColor(hex: look.foreground) }
        return RGB(hex: look.accent).luminance > 0.5 ? UIColor(hex: "1A1A1C") : .white
    }

    private func draw(_ mark: BookAppearance.PublisherMark, color: UIColor, in rect: CGRect) {
        let side = min(6, rect.width * 0.42)
        let frame = CGRect(x: rect.midX - side / 2, y: rect.maxY - 4 - side, width: side, height: side)
        let radii = CGSize(width: side / 2, height: side / 2)
        color.withAlphaComponent(0.85).setFill()
        switch mark {
        case .circle:
            UIBezierPath(ovalIn: frame).fill()
        case .square:
            UIBezierPath(roundedRect: frame, cornerRadius: 1).fill()
        case .arch:
            UIBezierPath(roundedRect: frame, byRoundingCorners: [.topLeft, .topRight], cornerRadii: radii).fill()
        case .leaf:
            let corners: UIRectCorner = [.topRight, .bottomLeft, .bottomRight]
            UIBezierPath(roundedRect: frame, byRoundingCorners: corners, cornerRadii: radii).fill()
        }
    }

    /// Writes from top to bottom, with the author at the foot when there is room.
    private func drawTitle(_ look: BookAppearance, in rect: CGRect, context: CGContext) {
        let length = rect.height, thickness = rect.width
        guard length > 12 else { return }
        let color = UIColor(hex: look.foreground)
        let title = SpineTextFitter(typeface: look.typeface, color: color, thickness: thickness, length: length)
            .fit(look.displayTitle)
        let titleSize = title.text.wrappedSize(width: length + 1)

        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: rect.maxX, y: rect.minY)
        context.rotate(by: .pi / 2)
        title.text.drawWrapped(
            in: CGRect(x: 0, y: (thickness - titleSize.height) / 2, width: length + 1, height: titleSize.height + 2))

        guard thickness >= 11, !look.author.isEmpty, !title.isMultiline else { return }
        let authorFont = look.typeface.font(size: max(5.6, title.fontSize * 0.72), isLight: true)
        let author = ArtDrawing.text(look.author, font: authorFont, color: color.withAlphaComponent(0.9))
        let authorSize = author.size()
        guard titleSize.width + authorSize.width + 9 <= length else { return }
        author.draw(at: CGPoint(x: length - authorSize.width - 1, y: (thickness - authorSize.height) / 2))
    }

    // MARK: - Lying flat

    enum FlatStyle {
        /// Title on the left, used on shelves.
        case shelf
        /// Centered title with the publisher mark, used on the piles.
        case pile
    }

    func drawFlat(_ book: Book, in rect: CGRect, fontSize: CGFloat, style: FlatStyle, context: CGContext) {
        if let photo = photo(of: book, length: rect.width, context: context) {
            withClippedBook(rect, context: context) {
                context.saveGState()
                // The photo is stored standing up: the top of the book goes to the left.
                context.translateBy(x: rect.minX, y: rect.maxY)
                context.rotate(by: -.pi / 2)
                let standing = CGRect(x: 0, y: 0, width: rect.height, height: rect.width)
                draw(photo, of: book, in: standing, context: context)
                context.restoreGState()
                withFaintShade(context) { ArtDrawing.shadeVertically(context, rect) }
            }
            return
        }
        let look = BookAppearance(book)
        let color = UIColor(hex: look.foreground)
        withClippedBook(rect, context: context) {
            UIColor(hex: look.background).setFill()
            context.fill(rect)
            if fontSize >= 4.5 {
                let margins: CGFloat = style == .pile ? 26 : 14
                let title = flatTitle(look, color: color, fontSize: fontSize, width: rect.width - margins)
                let size = title.size()
                let x = style == .pile ? rect.midX - 4 - size.width / 2 : rect.minX + 7
                title.draw(at: CGPoint(x: x, y: rect.midY - size.height / 2))
            }
            if style == .pile {
                let side = min(3.6, rect.height * 0.32)
                color.withAlphaComponent(0.8).setFill()
                context.fillEllipse(in: CGRect(x: rect.maxX - 10, y: rect.midY - side / 2, width: side, height: side))
            }
            ArtDrawing.shadeVertically(context, rect)
        }
    }

    private func flatTitle(
        _ look: BookAppearance, color: UIColor, fontSize: CGFloat, width: CGFloat
    ) -> NSAttributedString {
        var title = look.displayTitle
        while true {
            let text = ArtDrawing.text(title, font: look.typeface.font(size: fontSize), color: color)
            let textWidth = text.size().width
            if textWidth <= width { return text }
            let shorter = BookTitle.droppingLastWord(title)
            if shorter == title {
                let fittingFont = look.typeface.font(size: fontSize * width / textWidth)
                return ArtDrawing.text(title, font: fittingFont, color: color)
            }
            title = shorter
        }
    }

    private func withClippedBook(_ rect: CGRect, context: CGContext, draw: () -> Void) {
        UIGraphicsPushContext(context)
        context.saveGState()
        let radius = min(1.5, rect.width / 3, rect.height / 3)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        draw()
        context.restoreGState()
        UIGraphicsPopContext()
    }

    // MARK: - Real spines

    /// Sizes in which spine photos are decoded: the whole bookcase and one shelf up close.
    private static let photoPixels: (far: CGFloat, near: CGFloat) = (360, 900)
    /// A spine may be drawn a little wider than it is, but not so much that the letters look wrong.
    private static let maximumStretch: CGFloat = 1.25

    private func photo(of book: Book, length: CGFloat, context: CGContext) -> UIImage? {
        let transform = context.userSpaceToDeviceSpaceTransform
        let pixels = length * hypot(transform.a, transform.b)
        let sizes = Self.photoPixels
        return photos.spine(of: book, pixels: pixels <= sizes.far ? sizes.far : sizes.near)
    }

    /// Fills the spine with the photo. When the space is too wide, the colour of the book completes the sides.
    private func draw(_ photo: UIImage, of book: Book, in rect: CGRect, context: CGContext) {
        let widest = rect.height * photo.size.width / photo.size.height * Self.maximumStretch
        UIColor(hex: BookAppearance(book).background).setFill()
        context.fill(rect)
        context.interpolationQuality = .high
        photo.draw(in: rect.insetBy(dx: max(0, (rect.width - widest) / 2), dy: 0))
    }

    /// The photo already has the light of the room; this only separates each book from the next.
    private func withFaintShade(_ context: CGContext, draw: () -> Void) {
        context.saveGState()
        context.setAlpha(0.5)
        draw()
        context.restoreGState()
    }

    // MARK: - Rows

    /// One image with every standing spine of a shelf.
    func row(_ items: [(book: Book, spine: BookcaseLayout.Spine)], scale: CGFloat) -> UIImage {
        let height = BookcaseLayout.shelfHeight
        return .drawn(size: CGSize(width: BookcaseLayout.shelfWidth, height: height), scale: scale) { context in
            for (book, spine) in items {
                let rect = CGRect(
                    x: spine.x + 0.15, y: height - spine.height, width: spine.width - 0.3, height: spine.height)
                drawStanding(book, in: rect, context: context)
            }
        }
    }
}
