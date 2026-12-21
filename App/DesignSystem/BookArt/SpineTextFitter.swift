import UIKit

/// Finds how to write a title along a spine: shrink a little, break in two lines, or drop whole words from the end.
/// Words are never cut in the middle.
struct SpineTextFitter {
    struct Result {
        var text: NSAttributedString
        var fontSize: CGFloat
        var isMultiline: Bool
    }

    let typeface: SpineTypeface
    let color: UIColor
    /// Thickness of the spine.
    let thickness: CGFloat
    /// Space available along the spine.
    let length: CGFloat

    private static let minimumTwoLineThickness: CGFloat = 17
    private static let minimumFontSize: CGFloat = 5.4
    private static let twoLineMinimumFontSize: CGFloat = 6.4
    private static let maximumShrink: CGFloat = 0.72

    var preferredFontSize: CGFloat {
        switch thickness {
        case 24...: 13
        case 20...: 11.5
        case 16...: 10
        case 13...: 8.6
        case 10.5...: 7.4
        default: 6.4
        }
    }

    func fit(_ title: String) -> Result {
        let fontSize = preferredFontSize
        var title = title
        while true {
            let naturalWidth = width(of: title, fontSize: fontSize)
            if naturalWidth <= length { return singleLine(title, fontSize: fontSize) }
            if let twoLines = twoLines(title, maximumFontSize: fontSize) { return twoLines }

            let fittingSize = fontSize * length / naturalWidth
            if fittingSize >= max(Self.minimumFontSize, fontSize * Self.maximumShrink) {
                return singleLine(title, fontSize: fittingSize * 0.995)
            }
            let shorter = BookTitle.droppingLastWord(title)
            if shorter == title || shorter.isEmpty { return singleLine(title, fontSize: fittingSize * 0.99) }
            title = shorter
        }
    }

    private func singleLine(_ title: String, fontSize: CGFloat) -> Result {
        let text = ArtDrawing.text(title, font: typeface.font(size: fontSize), color: color)
        return Result(text: text, fontSize: fontSize, isMultiline: false)
    }

    private func twoLines(_ title: String, maximumFontSize: CGFloat) -> Result? {
        guard thickness >= Self.minimumTwoLineThickness, title.contains(" ") else { return nil }
        var fontSize = min(maximumFontSize, thickness * 0.47)
        while fontSize >= Self.twoLineMinimumFontSize {
            let font = typeface.font(size: fontSize)
            let text = ArtDrawing.text(title, font: font, color: color, lineHeight: 0.88)
            let height = text.wrappedSize(width: length).height
            let isAtMostTwoLines = height < fontSize * 2.7
            if isAtMostTwoLines, height <= thickness * 1.02, longestWordWidth(title, fontSize: fontSize) <= length {
                return Result(text: text, fontSize: fontSize, isMultiline: true)
            }
            fontSize -= 0.4
        }
        return nil
    }

    private func width(of string: String, fontSize: CGFloat) -> CGFloat {
        ArtDrawing.text(string, font: typeface.font(size: fontSize), color: color).size().width
    }

    private func longestWordWidth(_ string: String, fontSize: CGFloat) -> CGFloat {
        string.split(separator: " ").map { width(of: String($0), fontSize: fontSize) }.max() ?? 0
    }
}
