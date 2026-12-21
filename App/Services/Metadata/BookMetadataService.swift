import UIKit

struct BookDetails: Equatable {
    var title = ""
    var author = ""
    var publisher = ""
    var year = ""
    var pages = ""
    var summary = ""

    /// Uses the other source only for what is missing.
    func completed(with other: BookDetails) -> BookDetails {
        func pick(_ mine: String, _ theirs: String) -> String { mine.isEmpty ? theirs : mine }
        return BookDetails(
            title: pick(title, other.title), author: pick(author, other.author),
            publisher: pick(publisher, other.publisher), year: pick(year, other.year), pages: pick(pages, other.pages),
            summary: pick(summary, other.summary))
    }
}

/// Public information about a book. Only the ISBN ever leaves the phone.
protocol BookMetadataService: Sendable {
    func details(for isbn: ISBN) async -> BookDetails?
    func cover(for isbn: ISBN) async -> UIImage?
}

/// Google Books completed with Open Library.
struct OnlineBookMetadata: BookMetadataService {
    var session = URLSession.shared

    private static let smallestUsefulCover: CGFloat = 120

    func details(for isbn: ISBN) async -> BookDetails? {
        async let google = googleBooks(isbn)
        async let openLibrary = openLibrary(isbn)
        switch await (google, openLibrary) {
        case (let google?, let openLibrary?): return google.completed(with: openLibrary)
        case (let google, let openLibrary): return google ?? openLibrary
        }
    }

    func cover(for isbn: ISBN) async -> UIImage? {
        let sources = [
            "https://covers.openlibrary.org/b/isbn/\(isbn.value)-L.jpg?default=false",
            "https://books.google.com/books/content?vid=ISBN\(isbn.value)&printsec=frontcover&img=1&zoom=1",
        ]
        for source in sources {
            guard let data = await data(from: source), let image = UIImage(data: data) else { continue }
            // Missing covers come back as tiny images.
            if image.pixelSize.width >= Self.smallestUsefulCover { return image }
        }
        return nil
    }

    private func googleBooks(_ isbn: ISBN) async -> BookDetails? {
        await data(from: "https://www.googleapis.com/books/v1/volumes?q=isbn:\(isbn.value)")
            .flatMap(GoogleBooksResponse.details)
    }

    private func openLibrary(_ isbn: ISBN) async -> BookDetails? {
        await data(from: "https://openlibrary.org/api/books?bibkeys=ISBN:\(isbn.value)&format=json&jscmd=data")
            .flatMap(OpenLibraryResponse.details)
    }

    private func data(from address: String) async -> Data? {
        guard let url = URL(string: address) else { return nil }
        let request = URLRequest(url: url, timeoutInterval: 12)
        guard
            let (data, response) = try? await session.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return data
    }
}

// MARK: - Responses

enum GoogleBooksResponse {
    private struct Response: Decodable {
        struct Item: Decodable { var volumeInfo: Volume }
        struct Volume: Decodable {
            var title, subtitle, publisher, publishedDate, description: String?
            var authors: [String]?
            var pageCount: Int?
        }
        var items: [Item]?
    }

    static func details(from data: Data) -> BookDetails? {
        guard
            let volume = (try? JSONDecoder().decode(Response.self, from: data))?.items?.first?.volumeInfo,
            let title = volume.title
        else { return nil }
        return BookDetails(
            title: [title, volume.subtitle].compactMap { $0 }.joined(separator: ": "),
            author: volume.authors?.joined(separator: ", ") ?? "", publisher: volume.publisher ?? "",
            year: volume.publishedDate?.firstYear ?? "",
            pages: volume.pageCount.flatMap { $0 > 0 ? String($0) : nil } ?? "", summary: volume.description ?? "")
    }
}

enum OpenLibraryResponse {
    private struct Entry: Decodable {
        struct Named: Decodable { var name: String }
        var title, subtitle, publishDate: String?
        var authors, publishers: [Named]?
        var numberOfPages: Int?
    }

    static func details(from data: Data) -> BookDetails? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard
            let entry = (try? decoder.decode([String: Entry].self, from: data))?.values.first,
            let title = entry.title
        else { return nil }
        return BookDetails(
            title: [title, entry.subtitle].compactMap { $0 }.joined(separator: ": "),
            author: entry.authors?.map(\.name).joined(separator: ", ") ?? "",
            publisher: entry.publishers?.first?.name ?? "", year: entry.publishDate?.firstYear ?? "",
            pages: entry.numberOfPages.map(String.init) ?? "")
    }
}

extension String {
    /// "June 2004" → "2004".
    fileprivate var firstYear: String? { firstMatch(of: /\d{4}/).map { String($0.output) } }
}
