import UIKit

/// Helpers shared by everything that is drawn with Core Graphics. Safe to use outside the main thread.
enum ArtDrawing {
    private struct GrayStop {
        let location: CGFloat
        let gray: CGFloat
        let alpha: CGFloat
        init(_ location: CGFloat, gray: CGFloat, alpha: CGFloat) {
            self.location = location
            self.gray = gray
            self.alpha = alpha
        }
    }

    /// Light across a standing spine.
    static let spineShading = gradient([
        GrayStop(0, gray: 0, alpha: 0.36), GrayStop(0.11, gray: 1, alpha: 0.13), GrayStop(0.34, gray: 1, alpha: 0.03),
        GrayStop(0.72, gray: 0, alpha: 0.02), GrayStop(1, gray: 0, alpha: 0.4),
    ])

    /// Light across a book lying flat.
    static let flatShading = gradient([
        GrayStop(0, gray: 1, alpha: 0.16), GrayStop(0.22, gray: 1, alpha: 0), GrayStop(1, gray: 0, alpha: 0.34),
    ])

    private static func gradient(_ stops: [GrayStop]) -> CGGradient {
        let space = CGColorSpaceCreateDeviceRGB()
        let colors = stops.map { UIColor(white: $0.gray, alpha: $0.alpha).cgColor }
        return CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops.map(\.location))!
    }

    static func shadeHorizontally(_ context: CGContext, _ rect: CGRect) {
        context.saveGState()
        context.clip(to: rect)
        context.drawLinearGradient(
            spineShading, start: CGPoint(x: rect.minX, y: 0), end: CGPoint(x: rect.maxX, y: 0), options: [])
        context.restoreGState()
    }

    static func shadeVertically(_ context: CGContext, _ rect: CGRect) {
        context.saveGState()
        context.clip(to: rect)
        context.drawLinearGradient(
            flatShading, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
        context.restoreGState()
    }

    static func text(
        _ string: String, font: UIFont, color: UIColor, lineHeight: CGFloat = 1, alignment: NSTextAlignment = .natural
    ) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = lineHeight
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.alignment = alignment
        return NSAttributedString(
            string: string, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
    }
}

extension NSAttributedString {
    /// Size when broken into lines of at most `width`.
    func wrappedSize(width: CGFloat) -> CGSize {
        let limit = CGSize(width: width, height: .greatestFiniteMagnitude)
        return boundingRect(with: limit, options: [.usesLineFragmentOrigin], context: nil).size
    }

    func drawWrapped(in rect: CGRect) { draw(with: rect, options: [.usesLineFragmentOrigin], context: nil) }
}
