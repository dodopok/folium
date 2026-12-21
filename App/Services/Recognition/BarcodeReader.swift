import UIKit
import Vision

/// Finds the ISBN in the barcode of a photo. The live camera reads barcodes by itself.
enum BarcodeReader {
    static func isbn(in photo: UIImage) async -> ISBN? {
        guard let image = photo.cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let request = VNDetectBarcodesRequest()
            request.symbologies = [.ean13]
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).lazy.compactMap { $0.payloadStringValue.flatMap(ISBN.init) }.first
        }.value
    }
}
