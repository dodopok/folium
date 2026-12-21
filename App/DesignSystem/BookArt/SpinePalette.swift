import UIKit

/// Background, text and accent colours read from a photo, so the drawn spine matches the real book.
enum SpinePalette {
    private static let sampleSide = 24
    private static let minimumContrast = 0.22

    private struct Sample {
        var red = 0
        var green = 0
        var blue = 0
        var count = 0

        mutating func add(_ red: UInt8, _ green: UInt8, _ blue: UInt8) {
            self.red += Int(red)
            self.green += Int(green)
            self.blue += Int(blue)
            count += 1
        }

        var hex: String { String(format: "%02X%02X%02X", red / count, green / count, blue / count) }
        var luminance: Double { Double(RGB(hex: hex).luminance) }
    }

    static func colors(from image: UIImage) -> [String]? {
        guard let pixels = samplePixels(of: image) else { return nil }
        // Groups similar colours by the three most significant bits of each channel.
        var buckets: [Int: Sample] = [:]
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            let (red, green, blue) = (pixels[offset], pixels[offset + 1], pixels[offset + 2])
            let key = Int(red >> 5) << 6 | Int(green >> 5) << 3 | Int(blue >> 5)
            buckets[key, default: Sample()].add(red, green, blue)
        }
        let ranked = buckets.sorted { ($1.value.count, $0.key) < ($0.value.count, $1.key) }.map(\.value)
        guard let background = ranked.first else { return nil }
        let isLight = background.luminance > 0.55
        let accent = ranked.dropFirst().first { abs($0.luminance - background.luminance) > minimumContrast }
        return [background.hex, isLight ? "18181A" : "FFFFFF", accent?.hex ?? (isLight ? "28282C" : "E6E2D8")]
    }

    private static func samplePixels(of image: UIImage) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: sampleSide * sampleSide * 4)
        guard
            let source = image.cgImage,
            let context = CGContext(
                data: &pixels, width: sampleSide, height: sampleSide, bitsPerComponent: 8, bytesPerRow: sampleSide * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(x: 0, y: 0, width: sampleSide, height: sampleSide))
        return pixels
    }
}
