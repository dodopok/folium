import ImageIO
import UIKit

/// Photos taken in the app. Each one is a file on disk and a record of its own in iCloud.
final class PhotoStore: @unchecked Sendable {
    static let shared = PhotoStore(directory: AppDirectories.photos)

    private let directory: URL
    /// `NSCache` is thread-safe, which is what makes this type safe to share.
    private let cache = NSCache<NSString, UIImage>()
    private let proportions = NSCache<NSURL, NSNumber>()

    init(directory: URL) {
        self.directory = directory
        cache.totalCostLimit = 90_000_000
    }

    func url(for id: String) -> URL { directory.appendingPathComponent("\(id).jpg") }

    /// Saves a reduced copy and returns its id, or `nil` when the disk refuses it.
    func save(_ image: UIImage, longestSide: CGFloat = 1400) -> String? {
        let id = UUID().uuidString
        guard let data = image.resized(longestSide: longestSide).jpegData(compressionQuality: 0.82) else { return nil }
        do {
            try data.write(to: url(for: id), options: .atomic)
            return id
        } catch {
            return nil
        }
    }

    /// Stores a photo received from the other phone.
    func importFile(at source: URL, id: String) {
        let destination = url(for: id)
        guard !FileManager.default.fileExists(atPath: destination.path) else { return }
        try? FileManager.default.copyItem(at: source, to: destination)
    }

    func delete(_ id: String) { try? FileManager.default.removeItem(at: url(for: id)) }

    /// Decodes at the requested size, so lists never load full photos.
    func image(_ id: String, pixels: CGFloat = 700) -> UIImage? {
        thumbnail(at: url(for: id), key: "\(id)@\(Int(pixels))", pixels: pixels)
    }

    /// Cover that came with the app.
    func bundledCover(_ number: Int, pixels: CGFloat = 700) -> UIImage? {
        bundledCoverURL(number).flatMap { thumbnail(at: $0, key: "bundled-\(number)@\(Int(pixels))", pixels: pixels) }
    }

    func cover(of book: Book, pixels: CGFloat) -> UIImage? {
        book.coverPhotoID.flatMap { image($0, pixels: pixels) }
            ?? book.bundledCover.flatMap { bundledCover($0, pixels: pixels) }
    }

    /// Real spine of the book, standing up.
    func spine(of book: Book, pixels: CGFloat) -> UIImage? { book.spinePhotoID.flatMap { image($0, pixels: pixels) } }

    /// Whether the real spine can be shown. A photo may arrive from the other phone after its book.
    func hasSpine(of book: Book) -> Bool {
        book.spinePhotoID.map { FileManager.default.fileExists(atPath: url(for: $0).path) } ?? false
    }

    /// Height divided by width of the cover, read from the header of the file without decoding it.
    func coverProportion(of book: Book) -> CGFloat? {
        guard let url = coverURL(of: book) else { return nil }
        if let known = proportions.object(forKey: url as NSURL) { return CGFloat(known.doubleValue) }
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Double, width > 0,
            let height = properties[kCGImagePropertyPixelHeight] as? Double
        else { return nil }
        proportions.setObject(NSNumber(value: height / width), forKey: url as NSURL)
        return height / width
    }

    private func coverURL(of book: Book) -> URL? {
        if let id = book.coverPhotoID, FileManager.default.fileExists(atPath: url(for: id).path) { return url(for: id) }
        return book.bundledCover.flatMap(bundledCoverURL)
    }

    private func bundledCoverURL(_ number: Int) -> URL? {
        Bundle.main.url(forResource: "\(number)", withExtension: "jpg", subdirectory: "Covers")
    }

    private func thumbnail(at url: URL, key: String, pixels: CGFloat) -> UIImage? {
        if let cached = cache.object(forKey: key as NSString) { return cached }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        let image = UIImage(cgImage: thumbnail)
        cache.setObject(image, forKey: key as NSString, cost: thumbnail.bytesPerRow * thumbnail.height)
        return image
    }
}
