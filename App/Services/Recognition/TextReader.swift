import CoreGraphics
import ImageIO
import Vision

/// Direction in which the text runs in the photo.
enum TextDirection: CaseIterable {
    case horizontal, bottomToTop, topToBottom

    /// From the start to the end of the text, measured in pixels with the origin at the top left.
    init(from start: CGPoint, to end: CGPoint) {
        let x = end.x - start.x, y = end.y - start.y
        self = abs(x) >= abs(y) ? .horizontal : y > 0 ? .topToBottom : .bottomToTop
    }

    /// Sideways drift of a line with this direction, for each step along it.
    func lean(from start: CGPoint, to end: CGPoint) -> CGFloat {
        let x = end.x - start.x, y = end.y - start.y
        let (across, along) = self == .horizontal ? (y, x) : (x, y)
        return along == 0 ? 0 : across / along
    }
}

/// How the photo is turned before being read. Small letters often show up in one position and not in another.
enum PhotoTurn: CaseIterable {
    case none, clockwise, counterclockwise

    var orientation: CGImagePropertyOrientation {
        switch self {
        case .none: .up
        case .clockwise: .right
        case .counterclockwise: .left
        }
    }

    /// Converts a point of the turned photo to the original one. Both go from 0 to 1, from the top left.
    func original(_ point: CGPoint) -> CGPoint {
        switch self {
        case .none: point
        case .clockwise: CGPoint(x: point.y, y: 1 - point.x)
        case .counterclockwise: CGPoint(x: 1 - point.y, y: point.x)
        }
    }
}

struct TextLine: Equatable {
    var text: String
    /// From 0 to 1, with the origin at the top left of the photo.
    var box: CGRect
    var confidence: Float
    var direction = TextDirection.horizontal
    var turn = PhotoTurn.none
    /// How much the line drifts sideways for each step along it. Books lean on each other, so it is rarely zero.
    var lean: CGFloat = 0

    /// Height of the letters, whatever the direction. The box of a leaning line is much wider than its letters.
    var letterHeight: CGFloat {
        let (across, along) = direction == .horizontal ? (box.height, box.width) : (box.width, box.height)
        return max(across - abs(lean) * along, across * 0.1)
    }
}

/// Text recognition that runs on the phone.
enum TextReader {
    static func lines(in image: CGImage, turn: PhotoTurn = .none) async throws -> [TextLine] {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["pt-BR", "en-US", "es-ES"]
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: image, orientation: turn.orientation).perform([request])
            let size = CGSize(width: image.width, height: image.height)
            return (request.results ?? []).compactMap { line(from: $0, turn: turn, imageSize: size) }
        }.value
    }

    private static func line(
        from observation: VNRecognizedTextObservation, turn: PhotoTurn, imageSize: CGSize
    ) -> TextLine? {
        guard let candidate = observation.topCandidates(1).first else { return nil }
        // Vision counts from the bottom left. Its corners follow the text, so they also tell the direction.
        let corners = [observation.topLeft, observation.topRight, observation.bottomRight, observation.bottomLeft]
            .map { turn.original(CGPoint(x: $0.x, y: 1 - $0.y)) }
        let inPixels = corners.map { CGPoint(x: $0.x * imageSize.width, y: $0.y * imageSize.height) }
        let direction = TextDirection(from: inPixels[0], to: inPixels[1])
        return TextLine(
            text: candidate.string, box: CGRect(containing: corners), confidence: candidate.confidence,
            direction: direction, turn: turn, lean: direction.lean(from: corners[0], to: corners[1]))
    }
}

extension CGRect {
    fileprivate init(containing points: [CGPoint]) {
        let x = points.map(\.x), y = points.map(\.y)
        let origin = CGPoint(x: x.min() ?? 0, y: y.min() ?? 0)
        self.init(
            origin: origin, size: CGSize(width: (x.max() ?? 0) - origin.x, height: (y.max() ?? 0) - origin.y))
    }
}
