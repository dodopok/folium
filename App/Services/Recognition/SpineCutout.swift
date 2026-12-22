import UIKit

/// Cuts a spine found by the server out of its photo.
extension RecognizedSpine {
    /// Straight, in the position it has in the photo. `nil` when only the text was found, not the outline.
    func straightened(from photo: UIImage) -> UIImage? {
        guard let corners, let image = photo.cgImage else { return nil }
        return PhotoStraightener.straighten(image, corners: corners)
    }

    /// Straight and standing up, ready for the bookcase. `nil` when something hides part of the spine.
    func standing(from photo: UIImage) -> UIImage? {
        guard !isCovered, let image = straightened(from: photo) else { return nil }
        return isLyingFlat ? image.stoodUp : image
    }

    /// Size in pixels, along the edges of the spine when it leans.
    func size(in photo: UIImage) -> CGSize {
        let pixels = photo.pixelSize
        return corners?.size(in: pixels) ?? CGSize(width: box.width * pixels.width, height: box.height * pixels.height)
    }

    /// Thickness divided by height.
    func proportion(in photo: UIImage) -> Double? {
        guard corners != nil else { return nil }
        let size = size(in: photo)
        return isLyingFlat ? size.height / size.width : size.width / size.height
    }
}

extension UIImage {
    /// A spine lying flat, turned as if the book stood on the shelf with the title running down.
    fileprivate var stoodUp: UIImage {
        cgImage.map { UIImage(cgImage: $0, scale: 1, orientation: .right) } ?? self
    }
}

/// Why a photo did not give the spine of a book.
enum SpinePhotoFailure: Error {
    case notFound
    case incomplete
    /// Only the server finds the outline of a spine.
    case serverUnavailable

    var message: String {
        switch self {
        case .notFound: "Não achei a lombada na foto, tente mais perto"
        case .incomplete: "A lombada precisa aparecer inteira, sem nada na frente"
        case .serverUnavailable: "O servidor não respondeu, tente de novo mais tarde"
        }
    }
}

extension BookIdentifier {
    /// Spine of a known book in a photo that may show its neighbours too.
    func spine(of book: Book, in photo: UIImage) async throws -> RecognizedSpine {
        let spines = try await recognizer.spines(in: photo)
        if spines.contains(where: \.isApproximate) { throw SpinePhotoFailure.serverUnavailable }
        let matcher = TitleMatcher([book])
        let byTitle = spines.compactMap { spine in
            matcher.bestMatch(for: spine.asBook).map { (spine: spine, score: $0.score) }
        }.max { $0.score < $1.score }?.spine
        // A spine that cannot be read is still the one in the middle of the photo.
        let middle = CGPoint(x: 0.5, y: 0.5)
        guard let spine = byTitle ?? spines.first(where: { $0.box.contains(middle) }), spine.corners != nil else {
            throw SpinePhotoFailure.notFound
        }
        if spine.isCovered { throw SpinePhotoFailure.incomplete }
        return spine
    }
}
