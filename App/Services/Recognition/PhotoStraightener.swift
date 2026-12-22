import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Corners of something flat in a photo, from 0 to 1, with the origin at the top left.
struct PhotoCorners: Equatable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    private var clockwise: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    var bounds: CGRect {
        let xs = clockwise.map(\.x), ys = clockwise.map(\.y)
        let origin = CGPoint(x: xs.min()!, y: ys.min()!)
        return CGRect(
            origin: origin, size: CGSize(width: xs.max()! - origin.x, height: ys.max()! - origin.y))
    }

    /// Average length of the opposite sides, in pixels.
    func size(in photo: CGSize) -> CGSize {
        func length(_ start: CGPoint, _ end: CGPoint) -> CGFloat {
            hypot((end.x - start.x) * photo.width, (end.y - start.y) * photo.height)
        }
        return CGSize(
            width: (length(topLeft, topRight) + length(bottomLeft, bottomRight)) / 2,
            height: (length(topLeft, bottomLeft) + length(topRight, bottomRight)) / 2)
    }
}

extension PhotoCorners {
    /// Four pairs of coordinates, clockwise from the top left. `nil` when they do not outline anything.
    init?(_ coordinates: [[Double]]) {
        guard coordinates.count == 4, coordinates.allSatisfy({ $0.count == 2 }) else { return nil }
        let points = coordinates.map { CGPoint(x: $0[0], y: $0[1]) }
        self.init(topLeft: points[0], topRight: points[1], bottomRight: points[2], bottomLeft: points[3])
        guard isClockwise else { return nil }
    }

    /// Crossed or swapped corners would give a twisted picture.
    private var isClockwise: Bool {
        let points = clockwise
        return points.indices.allSatisfy { index in
            let (start, middle, end) = (points[index], points[(index + 1) % 4], points[(index + 2) % 4])
            return (middle.x - start.x) * (end.y - middle.y) > (middle.y - start.y) * (end.x - middle.x)
        }
    }
}

/// Cuts something flat out of a photo and undoes the perspective.
enum PhotoStraightener {
    private static let context = CIContext()

    static func straighten(_ photo: CGImage, corners: PhotoCorners) -> UIImage? {
        let size = CGSize(width: photo.width, height: photo.height)
        let bounds = corners.bounds
        // Working on a small piece is much faster than on the whole photo.
        let piece = CGRect(
            x: bounds.minX * size.width, y: bounds.minY * size.height, width: bounds.width * size.width,
            height: bounds.height * size.height
        ).insetBy(dx: -1, dy: -1).integral.intersection(CGRect(origin: .zero, size: size))
        guard !piece.isEmpty, let crop = photo.cropping(to: piece) else { return nil }

        // Core Image counts from the bottom.
        func pixel(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x * size.width - piece.minX, y: piece.maxY - point.y * size.height)
        }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = CIImage(cgImage: crop)
        filter.topLeft = pixel(corners.topLeft)
        filter.topRight = pixel(corners.topRight)
        filter.bottomLeft = pixel(corners.bottomLeft)
        filter.bottomRight = pixel(corners.bottomRight)
        guard let output = filter.outputImage, let result = context.createCGImage(output, from: output.extent) else {
            return nil
        }
        return UIImage(cgImage: result)
    }
}
