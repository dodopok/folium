import CoreImage
import UIKit

/// Typographic covers for books without a photo, and the blurred backdrop of the book page.
struct CoverRenderer {
    static let aspectRatio: CGFloat = 1.5

    var photos = PhotoStore.shared

    /// The photo when there is one, the typographic cover when there is not.
    func cover(of book: Book, width: CGFloat, scale: CGFloat) -> UIImage {
        photos.cover(of: book, pixels: max(120, width * Self.aspectRatio * scale))
            ?? typographicCover(of: book, width: width, scale: scale)
    }

    private enum Template: Int { case centered, footerBlock, topRule, framed }

    func typographicCover(of book: Book, width: CGFloat, scale: CGFloat) -> UIImage {
        let size = CGSize(width: width, height: width * Self.aspectRatio)
        return .drawn(size: size, scale: scale, isOpaque: true) { context in
            draw(book, in: CGRect(origin: .zero, size: size), context: context)
        }
    }

    private func draw(_ book: Book, in rect: CGRect, context: CGContext) {
        let look = BookAppearance(book)
        let template = Template(rawValue: look.variant % 4) ?? .centered
        let color = UIColor(hex: look.foreground), accent = UIColor(hex: look.accent)
        UIColor(hex: look.background).setFill()
        context.fill(rect)

        switch template {
        case .centered: break
        case .footerBlock:
            accent.setFill()
            context.fill(CGRect(x: 0, y: rect.height * 0.68, width: rect.width, height: rect.height * 0.32))
        case .topRule:
            accent.setFill()
            context.fill(CGRect(x: 0, y: 0, width: rect.width, height: rect.height * 0.045))
        case .framed:
            let frame = UIBezierPath(rect: rect.insetBy(dx: rect.width * 0.05, dy: rect.width * 0.05))
            frame.lineWidth = max(0.7, rect.width * 0.007)
            color.setStroke()
            frame.stroke()
        }

        let alignment: NSTextAlignment = template == .centered || template == .framed ? .center : .left
        let margin = rect.width * (template == .framed ? 0.13 : 0.1)
        let area = rect.insetBy(dx: margin, dy: margin)
        drawTitle(book, look: look, template: template, alignment: alignment, area: area, cover: rect, color: color)

        var authorColor = color
        if template == .footerBlock {
            authorColor = RGB(hex: look.accent).luminance > 0.5 ? UIColor(hex: "1A1A1C") : .white
        }
        drawAuthor(book.mainAuthor, alignment: alignment, area: area, cover: rect, color: authorColor)
    }

    private func drawTitle(
        _ book: Book, look: BookAppearance, template: Template, alignment: NSTextAlignment, area: CGRect, cover: CGRect,
        color: UIColor
    ) {
        let fullTitle = book.title.count > 58 ? look.title : book.title
        let title = look.typeface.isUppercased ? fullTitle.uppercased() : fullTitle
        func text(_ string: String, _ size: CGFloat) -> NSAttributedString {
            let font = look.typeface.font(size: size)
            return ArtDrawing.text(string, font: font, color: color, lineHeight: 0.93, alignment: alignment)
        }

        var fontSize = cover.width * (title.count > 42 ? 0.092 : title.count > 22 ? 0.112 : 0.145)
        let longestWord = title.split(separator: " ").map { text(String($0), fontSize).size().width }.max() ?? 0
        if longestWord > area.width { fontSize *= area.width / longestWord * 0.99 }

        let top = area.minY + (template == .topRule ? cover.width * 0.03 : 0)
        let maximumHeight = cover.height * (template == .footerBlock ? 0.62 : 0.74) - top
        while fontSize > 4, text(title, fontSize).wrappedSize(width: area.width + 0.5).height > maximumHeight {
            fontSize *= 0.92
        }
        text(title, fontSize).drawWrapped(
            in: CGRect(x: area.minX, y: top, width: area.width + 0.5, height: maximumHeight + 4))
    }

    private func drawAuthor(_ name: String, alignment: NSTextAlignment, area: CGRect, cover: CGRect, color: UIColor) {
        guard !name.isEmpty else { return }
        func text(_ size: CGFloat) -> NSAttributedString {
            ArtDrawing.text(name, font: .systemFont(ofSize: size), color: color, alignment: alignment)
        }
        var fontSize = max(3.4, cover.width * 0.062)
        if text(fontSize).size().width > area.width * 1.9 { fontSize *= 0.85 }
        let height = text(fontSize).wrappedSize(width: area.width).height
        text(fontSize).drawWrapped(
            in: CGRect(x: area.minX, y: area.maxY - height, width: area.width, height: height + 1))
    }
}

enum BackdropRenderer {
    private static let context = CIContext()

    /// Heavily blurred copy, small because it is always stretched.
    static func blurred(_ image: UIImage) -> UIImage? {
        guard let source = image.resized(longestSide: 160).cgImage else { return nil }
        let input = CIImage(cgImage: source)
        let output = input.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 14])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.2])
            .cropped(to: input.extent)
        return context.createCGImage(output, from: input.extent).map { UIImage(cgImage: $0) }
    }
}
