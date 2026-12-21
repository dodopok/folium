import UIKit

extension UIImage {
    var pixelSize: CGSize { CGSize(width: size.width * scale, height: size.height * scale) }

    /// Limits the longest side, in pixels, and bakes in the camera orientation.
    func resized(longestSide: CGFloat) -> UIImage {
        let original = pixelSize
        let factor = min(1, longestSide / max(original.width, original.height))
        if factor == 1, imageOrientation == .up, scale == 1 { return self }
        let target = CGSize(width: (original.width * factor).rounded(), height: (original.height * factor).rounded())
        return UIImage.drawn(size: target, scale: 1, isOpaque: true) { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Cuts a rectangle given in pixels.
    func cropped(to rect: CGRect) -> UIImage? {
        let visible = rect.integral.intersection(CGRect(origin: .zero, size: pixelSize))
        guard !visible.isEmpty else { return nil }
        return cgImage?.cropping(to: visible).map { UIImage(cgImage: $0) }
    }

    static func drawn(
        size: CGSize, scale: CGFloat, isOpaque: Bool = false, _ draw: (CGContext) -> Void
    ) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = isOpaque
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
    }
}
