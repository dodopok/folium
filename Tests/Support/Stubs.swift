import UIKit

@testable import Folium

/// Gives back prepared readings instead of looking at the photo.
struct StubRecognizer: Recognizer {
    var book: RecognizedBook?
    var spines: [RecognizedSpine] = []
    var comic: RecognizedComic?
    var error: (any Error)?

    func book(in photo: UIImage) async throws -> RecognizedBook? { try result(book) }
    func spines(in photo: UIImage) async throws -> [RecognizedSpine] { try result(spines) }
    func comic(in photo: UIImage) async throws -> RecognizedComic? { try result(comic) }

    private func result<Value>(_ value: Value) throws -> Value {
        if let error { throw error }
        return value
    }
}

struct StubMetadata: BookMetadataService {
    var details: BookDetails?
    var results: [OnlineBook] = []
    var cover: UIImage?

    func search(_ query: String) async throws -> [OnlineBook] { results }
    func details(for isbn: ISBN) async -> BookDetails? { details }
    func cover(for isbn: ISBN) async -> UIImage? { cover }
    func cover(for book: OnlineBook) async -> UIImage? { cover }
}

/// Answers requests without a network. Each test uses its own host, so tests can run at the same time.
final class StubURLProtocol: URLProtocol {
    typealias Handler = @Sendable (URLRequest, Data) -> (status: Int, body: String)

    /// Answer this status to drop the connection.
    static let connectionLost = -1

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handlers: [String: Handler] = [:]

    static func session(host: String, handler: @escaping Handler) -> URLSession {
        lock.withLock { handlers[host] = handler }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard
            let url = request.url, let host = url.host(), let handler = Self.lock.withLock({ Self.handlers[host] })
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        let (status, body) = handler(request, request.httpBodyStream.map(Self.read) ?? request.httpBody ?? Data())
        if status == Self.connectionLost {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
