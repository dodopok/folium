import UIKit
import Vision

/// Finds the cover in a photo and straightens it.
enum CoverExtractor {
    static func cover(in photo: UIImage) async -> UIImage? {
        guard let image = photo.cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let request = VNDetectRectanglesRequest.forCovers()
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return request.results?.first.flatMap { PhotoStraightener.straighten(image, corners: PhotoCorners($0)) }
        }.value
    }
}

extension PhotoCorners {
    /// Vision counts from the bottom.
    fileprivate init(_ rectangle: VNRectangleObservation) {
        func flipped(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: 1 - point.y) }
        self.init(
            topLeft: flipped(rectangle.topLeft), topRight: flipped(rectangle.topRight),
            bottomRight: flipped(rectangle.bottomRight), bottomLeft: flipped(rectangle.bottomLeft))
    }
}

extension VNDetectRectanglesRequest {
    /// Tuned for a book or comic cover that takes up a good part of the photo.
    static func forCovers() -> VNDetectRectanglesRequest {
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.5
        request.maximumAspectRatio = 0.95
        request.minimumSize = 0.35
        request.minimumConfidence = 0.7
        request.quadratureTolerance = 20
        request.maximumObservations = 1
        return request
    }
}
