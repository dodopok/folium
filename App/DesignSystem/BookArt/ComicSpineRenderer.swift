import UIKit

/// Draws rows of comic spines, which are too thin for text.
enum ComicSpineRenderer {
    static func monicaJovemRow(issues: [Int], spineWidth: CGFloat, height: CGFloat, scale: CGFloat) -> UIImage {
        let size = CGSize(width: spineWidth * CGFloat(max(1, issues.count)), height: height)
        return .drawn(size: size, scale: scale) { context in
            for (index, issue) in issues.enumerated() {
                let rect = CGRect(x: CGFloat(index) * spineWidth, y: 0, width: spineWidth - 0.15, height: height)
                UIColor(hex: ComicAppearance(issue: issue).background).setFill()
                context.fill(rect)
                UIColor.white.setFill()
                context.fill(CGRect(x: rect.minX, y: 0, width: rect.width, height: height * 0.14))
                ArtDrawing.shadeHorizontally(context, rect)
            }
        }
    }

    private static let agedPaperColors = ["C9BFA9", "A9483B", "D4C9B0", "52707C", "B9AE97", "C49A45"]
    private static let maximumDrawnMagazines = 76

    static func classicRow(count: Int, scale: CGFloat) -> UIImage {
        let widths = (0..<min(count, maximumDrawnMagazines)).map { 3.4 + CGFloat(stableHash($0, salt: 4) % 3) * 0.6 }
        let height: CGFloat = 102
        return .drawn(size: CGSize(width: max(4, widths.reduce(0, +)), height: height), scale: scale) { context in
            var x: CGFloat = 0
            for (index, width) in widths.enumerated() {
                let spineHeight = 98 + CGFloat(stableHash(index, salt: 2) % 4)
                let rect = CGRect(x: x, y: height - spineHeight, width: width - 0.2, height: spineHeight)
                UIColor(hex: agedPaperColors[stableHash(index, salt: 3) % agedPaperColors.count]).setFill()
                context.fill(rect)
                ArtDrawing.shadeHorizontally(context, rect)
                x += width
            }
        }
    }
}
