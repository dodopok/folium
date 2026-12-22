import Foundation
import UIKit

/// Asks Claude through the family's small server, which is the only place that knows the key.
struct ServerRecognizer: Recognizer {
    struct Configuration: Equatable, Sendable {
        var baseURL: URL
        var token: String

        /// Reads the values that the build put in Info.plist. `nil` while the server is not set up.
        init?(info: [String: Any]) {
            guard
                let host = (info["FoliumServerHost"] as? String)?.trimmed, !host.isEmpty,
                let token = (info["FoliumAppToken"] as? String)?.trimmed, !token.isEmpty,
                let url = URL(string: "\(host.hasPrefix("localhost") ? "http" : "https")://\(host)")
            else { return nil }
            baseURL = url
            self.token = token
        }

        static let bundled = Configuration(info: Bundle.main.infoDictionary ?? [:])
    }

    enum Failure: Error, Equatable {
        case badResponse(status: Int)
        case unreadablePhoto
    }

    private enum Kind: String, Encodable { case book, shelf, comic }

    private struct Request: Encodable {
        var kind: Kind
        /// JPEG in base 64.
        var image: String
    }

    /// Longest side Claude can see without shrinking the photo again.
    private static let longestSide: CGFloat = 2576
    private static let coverLongestSide: CGFloat = 1400

    /// How many times a photo is sent when the connection drops.
    private static let attempts = 4

    let configuration: Configuration
    var session = URLSession.shared

    func book(in photo: UIImage) async throws -> RecognizedBook? {
        let response: BookResponse = try await send(photo, as: .book, longestSide: Self.coverLongestSide)
        return response.recognizedBook
    }

    func spines(in photo: UIImage) async throws -> [RecognizedSpine] {
        let response: ShelfResponse = try await send(photo, as: .shelf, longestSide: Self.longestSide)
        return response.spines.compactMap(\.recognizedSpine)
    }

    func comic(in photo: UIImage) async throws -> RecognizedComic? {
        let response: ComicResponse = try await send(photo, as: .comic, longestSide: Self.coverLongestSide)
        return response.recognizedComic
    }

    private func send<Response: Decodable>(
        _ photo: UIImage, as kind: Kind, longestSide: CGFloat
    ) async throws -> Response {
        guard let jpeg = photo.resized(longestSide: longestSide).jpegData(compressionQuality: 0.85) else {
            throw Failure.unreadablePhoto
        }
        var request = URLRequest(url: configuration.baseURL.appendingPathComponent("v1/identify"))
        request.httpMethod = "POST"
        // Nothing comes back until the whole photo is read, and a full shelf can take minutes.
        request.timeoutInterval = kind == .shelf ? 240 : 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(configuration.token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(Request(kind: kind, image: jpeg.base64EncodedString()))
        let (data, response) = try await answer(to: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Failure.badResponse(status: status) }
        return try JSONDecoder().decode(Response.self, from: data)
    }

    /// iOS closes the connection when the phone locks or another app opens, but the server goes on reading. The same
    /// photo sent again gets that reading.
    private func answer(to request: URLRequest) async throws -> (Data, URLResponse) {
        for _ in 1..<Self.attempts {
            do {
                return try await session.data(for: request)
            } catch let error as URLError where error.code == .networkConnectionLost {
                await Self.waitUntilOnScreen()
                try Task.checkCancellation()
            }
        }
        return try await session.data(for: request)
    }

    /// Anything sent from the background would be lost again.
    @MainActor
    private static func waitUntilOnScreen() async {
        guard UIApplication.shared.applicationState == .background else { return }
        for await _ in NotificationCenter.default.notifications(named: UIApplication.willEnterForegroundNotification) {
            return
        }
    }
}

// MARK: - Contract with the server

private struct BookResponse: Decodable {
    var found: Bool
    var title, subtitle, author, publisher, year, isbn: String
    var confidence: RecognitionConfidence

    var recognizedBook: RecognizedBook? {
        guard found, !title.trimmed.isEmpty else { return nil }
        return RecognizedBook(
            title: title.trimmed, subtitle: subtitle.trimmed, author: author.trimmed, publisher: publisher.trimmed,
            year: year.trimmed, isbn: ISBN(isbn)?.value ?? "", confidence: confidence)
    }
}

private struct ShelfResponse: Decodable {
    struct Spine: Decodable {
        /// Left, top, right and bottom, from 0 to 1.
        var box: [Double]
        /// Clockwise from the top left. A server from before this field only sends the box.
        var corners: [[Double]]?
        var isCovered: Bool?
        var title, author, publisher: String
        var isLyingFlat, isLegible, readsUpwards: Bool

        var recognizedSpine: RecognizedSpine? {
            guard box.count == 4, box[2] > box[0], box[3] > box[1] else { return nil }
            return RecognizedSpine(
                box: CGRect(x: box[0], y: box[1], width: box[2] - box[0], height: box[3] - box[1]),
                corners: corners.flatMap(PhotoCorners.init), isCovered: isCovered ?? false,
                title: title.trimmed, author: author.trimmed, publisher: publisher.trimmed,
                isLyingFlat: isLyingFlat, isLegible: isLegible,
                direction: isLyingFlat ? .horizontal : readsUpwards ? .bottomToTop : .topToBottom)
        }
    }

    var spines: [Spine]
}

private struct ComicResponse: Decodable {
    var found: Bool
    var series: String
    var number: Int?
    var alternatives: [Int]
    var confidence: RecognitionConfidence
    var isMonicaJovem: Bool

    var recognizedComic: RecognizedComic? {
        guard found else { return nil }
        return RecognizedComic(
            series: isMonicaJovem ? MonicaJovem.series : series.trimmed, number: number,
            alternatives: alternatives, confidence: confidence)
    }
}
