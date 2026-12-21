import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// Finds the cover in a photo and straightens it.
enum CoverExtractor {
    private static let context = CIContext()

    static func cover(in photo: UIImage) async -> UIImage? {
        guard let image = photo.cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let request = VNDetectRectanglesRequest.forCovers()
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return request.results?.first.flatMap { straighten(image, corners: $0) }
        }.value
    }

    private static func straighten(_ image: CGImage, corners: VNRectangleObservation) -> UIImage? {
        let input = CIImage(cgImage: image)
        func pixel(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x * input.extent.width, y: point.y * input.extent.height)
        }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = input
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
