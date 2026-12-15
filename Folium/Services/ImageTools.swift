import UIKit
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

/// Quatro cantos em coordenadas de 0 a 1, com a origem em cima à esquerda.
struct Quad: Equatable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    static let inset = Quad(
        topLeft: CGPoint(x: 0.2, y: 0.08),
        topRight: CGPoint(x: 0.8, y: 0.08),
        bottomRight: CGPoint(x: 0.8, y: 0.92),
        bottomLeft: CGPoint(x: 0.2, y: 0.92)
    )

    var points: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    subscript(index: Int) -> CGPoint {
        get { points[index] }
        set {
            let p = CGPoint(x: min(1, max(0, newValue.x)), y: min(1, max(0, newValue.y)))
            switch index {
            case 0: topLeft = p
            case 1: topRight = p
            case 2: bottomRight = p
            default: bottomLeft = p
            }
        }
    }
}

extension UIImage {
    /// Corrige a orientação e limita o tamanho.
    func normalized(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > 0 else { return self }
        let ratio = min(1, maxSide / longest)
        let target = CGSize(width: max(1, floor(size.width * ratio)), height: max(1, floor(size.height * ratio)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Recorte por um retângulo em coordenadas de 0 a 1.
    func cropped(to unit: CGRect) -> UIImage? {
        guard let cg = cgImage else { return nil }
        let width = CGFloat(cg.width)
        let height = CGFloat(cg.height)
        let rect = CGRect(x: unit.minX * width, y: unit.minY * height, width: unit.width * width, height: unit.height * height)
            .integral
            .intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard rect.width >= 2, rect.height >= 2, let piece = cg.cropping(to: rect) else { return nil }
        return UIImage(cgImage: piece)
    }

    /// Lombada pronta para guardar: em pé e leve.
    func spineData() -> Data? {
        normalized(maxSide: 900).jpegData(compressionQuality: 0.82)
    }

    func coverData() -> Data? {
        normalized(maxSide: 900).jpegData(compressionQuality: 0.82)
    }

    func rotated(clockwise: Bool) -> UIImage {
        let target = CGSize(width: size.height, height: size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: target.width / 2, y: target.height / 2)
            cg.rotate(by: clockwise ? .pi / 2 : -.pi / 2)
            draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        }
    }
}

enum Straighten {
    private static let context = CIContext()

    /// Endireita o trecho marcado pelos quatro cantos.
    static func correct(_ image: UIImage, quad: Quad) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let input = CIImage(cgImage: cg)
        let width = input.extent.width
        let height = input.extent.height
        // O Core Image mede de baixo para cima.
        func point(_ unit: CGPoint) -> CGPoint { CGPoint(x: unit.x * width, y: (1 - unit.y) * height) }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = input
        filter.topLeft = point(quad.topLeft)
        filter.topRight = point(quad.topRight)
        filter.bottomRight = point(quad.bottomRight)
        filter.bottomLeft = point(quad.bottomLeft)
        guard let output = filter.outputImage,
              let result = context.createCGImage(output, from: output.extent)
        else { return nil }
        return UIImage(cgImage: result)
    }
}

enum SpineVision {
    /// Procura sozinho o retângulo da lombada na foto.
    static func detectQuad(in image: UIImage) async -> Quad? {
        guard let cg = image.cgImage else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNDetectRectanglesRequest()
                request.minimumAspectRatio = 0.03
                request.maximumAspectRatio = 1
                request.minimumSize = 0.15
                request.minimumConfidence = 0.4
                request.quadratureTolerance = 25
                request.maximumObservations = 6
                let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                try? handler.perform([request])
                func area(_ box: VNRectangleObservation) -> CGFloat {
                    box.boundingBox.width * box.boundingBox.height
                }
                let best = (request.results ?? []).max { area($0) < area($1) }
                // O Vision mede de baixo para cima.
                func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: 1 - p.y) }
                let quad = best.map {
                    Quad(topLeft: flip($0.topLeft), topRight: flip($0.topRight), bottomRight: flip($0.bottomRight), bottomLeft: flip($0.bottomLeft))
                }
                continuation.resume(returning: quad)
            }
        }
    }

    /// Lê o texto da lombada no próprio aparelho, tentando em pé e deitada.
    static func readText(in image: UIImage) async -> String {
        guard let cg = image.cgImage else { return "" }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var found: [String] = []
                let orientations: [CGImagePropertyOrientation] = [.up, .right, .left]
                for orientation in orientations {
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.recognitionLanguages = ["pt-BR", "en-US"]
                    request.usesLanguageCorrection = true
                    let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation, options: [:])
                    try? handler.perform([request])
                    for observation in request.results ?? [] {
                        if let candidate = observation.topCandidates(1).first, candidate.confidence > 0.3 {
                            found.append(candidate.string)
                        }
                    }
                }
                continuation.resume(returning: found.joined(separator: " "))
            }
        }
    }
}

final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(_ key: String, data: Data?) -> UIImage? {
        guard let data else { return nil }
        let name = "\(key)-\(data.count)" as NSString
        if let hit = cache.object(forKey: name) { return hit }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: name)
        return image
    }
}
