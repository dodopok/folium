import UIKit

@testable import Folium

/// Draws a shelf with known titles, to test the reading with the real text recognition.
enum DrawnShelf {
    struct Spine {
        var title: String
        var direction: TextDirection
        var color: UIColor
    }

    private static let spineSize = CGSize(width: 130, height: 1100)
    private static let margin: CGFloat = 80

    static func photo(_ spines: [Spine]) -> UIImage {
        let size = CGSize(
            width: margin * 2 + spineSize.width * CGFloat(spines.count), height: spineSize.height + margin * 2)
        return UIImage.drawn(size: size, scale: 1, isOpaque: true) { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, spine) in spines.enumerated() {
                let origin = CGPoint(x: margin + spineSize.width * CGFloat(index), y: margin)
                draw(spine, in: CGRect(origin: origin, size: spineSize).insetBy(dx: 3, dy: 0), context: context)
            }
        }
    }

    private static func draw(_ spine: Spine, in rect: CGRect, context: CGContext) {
        spine.color.setFill()
        context.fill(rect)
        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.midY)
        context.rotate(by: spine.direction == .topToBottom ? .pi / 2 : -.pi / 2)
        let text = NSAttributedString(
            string: spine.title,
            attributes: [.font: UIFont.systemFont(ofSize: 58, weight: .bold), .foregroundColor: UIColor.white])
        let size = text.size()
        text.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
        context.restoreGState()
    }
}
