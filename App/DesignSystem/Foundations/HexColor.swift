import SwiftUI

/// Red, green and blue from 0 to 1, read from "RRGGBB".
struct RGB: Equatable {
    var red, green, blue: CGFloat

    init(hex: String) {
        let value = Int(hex, radix: 16) ?? 0
        red = CGFloat((value >> 16) & 255) / 255
        green = CGFloat((value >> 8) & 255) / 255
        blue = CGFloat(value & 255) / 255
    }

    /// Perceived brightness from 0 to 1.
    var luminance: CGFloat { 0.299 * red + 0.587 * green + 0.114 * blue }

    func distance(to other: RGB) -> CGFloat {
        hypot(hypot(red - other.red, green - other.green), blue - other.blue)
    }
}

extension UIColor {
    convenience init(hex: String) {
        let rgb = RGB(hex: hex)
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }
}

extension Color {
    init(hex: String) { self.init(uiColor: UIColor(hex: hex)) }
}
