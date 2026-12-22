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

/// A book found on the internet, before anyone decides to keep it.
struct OnlineBook: Identifiable, Equatable {
    /// Where it came from and its number there.
    var id: String
    var details: BookDetails
    var isbn: ISBN?
    /// Known to exist, unlike the covers guessed from the ISBN.
    var coverURL: URL?
}

/// Public information about books. Only an ISBN or what was typed in the search ever leaves the phone.
protocol BookMetadataService: Sendable {
    /// Finds books by title, author or both. Throws when no source could be reached.
    func search(_ query: String) async throws -> [OnlineBook]
    func details(for isbn: ISBN) async -> BookDetails?
    func cover(for isbn: ISBN) async -> UIImage?
    func cover(for book: OnlineBook) async -> UIImage?
}

/// Google Books, Open Library and, for an ISBN, BrasilAPI, which also asks the Brazilian ISBN agency.
struct OnlineBookMetadata: BookMetadataService {
    enum Failure: Error { case unreachable }

    var session = URLSession.shared
    /// Google refuses most requests without a key. The other sources need none.
    var googleKey = (Bundle.main.object(forInfoDictionaryKey: "FoliumGoogleBooksKey") as? String)?.trimmed ?? ""

    private static let smallestUsefulCover: CGFloat = 120
    private static let resultsPerSource = 20

    func search(_ query: String) async throws -> [OnlineBook] {
        async let google = googleBooks(matching: query, limit: Self.resultsPerSource)
        async let openLibrary = openLibraryBooks(matching: query)
        let answers = await [google, openLibrary].compactMap { $0 }
        guard !answers.isEmpty else { throw Failure.unreachable }
        return OnlineBook.merged(answers.flatMap { $0 }, for: query)
    }

    func details(for isbn: ISBN) async -> BookDetails? {
        async let google = googleBooks(matching: "isbn:\(isbn.value)", limit: 1)?.first?.details
        async let brasilAPI = brasilAPI(isbn)
        async let openLibrary = openLibrary(isbn)
        let found = await [google, brasilAPI, openLibrary].compactMap { $0 }
        guard let first = found.first else { return nil }
        return found.dropFirst().reduce(first) { $0.completed(with: $1) }
    }

    func cover(for isbn: ISBN) async -> UIImage? {
        await firstCover(at: [Self.openLibraryCover(isbn), Self.googleCover(isbn)])
    }

    func cover(for book: OnlineBook) async -> UIImage? {
        await firstCover(at: [
            book.isbn.flatMap(Self.openLibraryCover), book.coverURL, book.isbn.flatMap(Self.googleCover),
        ])
    }

    private static func openLibraryCover(_ isbn: ISBN) -> URL? {
        URL(string: "https://covers.openlibrary.org/b/isbn/\(isbn.value)-L.jpg?default=false")
    }

    private static func googleCover(_ isbn: ISBN) -> URL? {
        URL(string: "https://books.google.com/books/content?vid=ISBN\(isbn.value)&printsec=frontcover&img=1&zoom=1")
    }

    private func firstCover(at addresses: [URL?]) async -> UIImage? {
        for address in addresses.compactMap({ $0 }) {
            guard let data = await data(from: address), let image = UIImage(data: data) else { continue }
            // Missing covers come back as tiny images.
            if image.pixelSize.width >= Self.smallestUsefulCover { return image }
        }
        return nil
    }

    // MARK: - Sources

    /// `nil` when Google did not answer, which is different from finding nothing.
    private func googleBooks(matching query: String, limit: Int) async -> [OnlineBook]? {
        var parameters = ["q": query, "maxResults": String(limit), "printType": "books"]
        if !googleKey.isEmpty { parameters["key"] = googleKey }
        return await data(from: "https://www.googleapis.com/books/v1/volumes", parameters)
            .flatMap(GoogleBooksResponse.books)
    }

    private func openLibraryBooks(matching query: String) async -> [OnlineBook]? {
        // `lang` puts Portuguese editions first without hiding the others.
        await data(
            from: "https://openlibrary.org/search.json",
            [
                "q": query, "lang": "pt", "limit": String(Self.resultsPerSource),
                "fields": OpenLibrarySearchResponse.fields,
            ]
        ).flatMap(OpenLibrarySearchResponse.books)
    }

    private func openLibrary(_ isbn: ISBN) async -> BookDetails? {
        await data(
            from: "https://openlibrary.org/api/books",
            ["bibkeys": "ISBN:\(isbn.value)", "format": "json", "jscmd": "data"]
        ).flatMap(OpenLibraryResponse.details)
    }

    private func brasilAPI(_ isbn: ISBN) async -> BookDetails? {
        await data(from: "https://brasilapi.com.br/api/isbn/v1/\(isbn.value)").flatMap(BrasilAPIResponse.details)
    }

    private func data(from address: String, _ parameters: [String: String] = [:]) async -> Data? {
        guard var components = URLComponents(string: address) else { return nil }
        if !parameters.isEmpty {
            components.queryItems = parameters.sorted { $0.key < $1.key }.map(URLQueryItem.init)
        }
        guard let url = components.url else { return nil }
        return await data(from: url)
    }

    private func data(from url: URL) async -> Data? {
        var request = URLRequest(url: url, timeoutInterval: 12)
        if url.host() == "www.googleapis.com", let bundleID = Bundle.main.bundleIdentifier {
            // Lets the key be restricted to this app in the Google console.
            request.setValue(bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        }
        guard
            let (data, response) = try? await session.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return data
    }
}

extension OnlineBook {
    /// Less than this share of the search in the title and author means another book.
    private static let smallestRelevance = 0.5

    /// One list from all sources: each edition once, the closest to the search first.
    static func merged(_ books: [OnlineBook], for query: String) -> [OnlineBook] {
        var seen = Set<String>()
        let words = TitleMatcher.words(query)
        return
            books
            .filter { seen.insert($0.isbn?.value ?? "\($0.details.title) \($0.details.author)".normalized).inserted }
            .map { (book: $0, relevance: $0.relevance(to: words)) }
            .filter { $0.relevance >= smallestRelevance }
            .enumerated()
            // The order of the source breaks ties.
            .sorted { ($1.element.relevance, $0.offset) < ($0.element.relevance, $1.offset) }
            .map(\.element.book)
    }

    /// Share of the searched letters that are in the title, the author or the publisher.
    private func relevance(to words: [String]) -> Double {
        let known = TitleMatcher.words("\(details.title) \(details.author) \(details.publisher)")
        let found = words.filter { word in
            // The last word may still be half typed.
            known.contains { TitleMatcher.isSameWord(word, $0) || $0.hasPrefix(word) }
        }
        func letters(_ words: [String]) -> Int { words.reduce(0) { $0 + $1.count } }
        return Double(letters(found)) / Double(max(1, letters(words)))
    }
}

// MARK: - Responses

enum GoogleBooksResponse {
    private struct Response: Decodable {
        struct Item: Decodable {
            var id: String?
            var volumeInfo: Volume
        }
        struct Volume: Decodable {
            var title, subtitle, publisher, publishedDate, description: String?
            var authors: [String]?
            var pageCount: Int?
            var industryIdentifiers: [Identifier]?
            var imageLinks: Images?
        }
        struct Identifier: Decodable { var identifier: String }
        struct Images: Decodable { var thumbnail: String? }
        var items: [Item]?
    }

    static func details(from data: Data) -> BookDetails? { books(from: data)?.first?.details }

    static func books(from data: Data) -> [OnlineBook]? {
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        return (response.items ?? []).compactMap { item in
            let volume = item.volumeInfo
            guard let title = volume.title else { return nil }
            let details = BookDetails(
                title: fullTitle(title, volume.subtitle), author: volume.authors?.joined(separator: ", ") ?? "",
                publisher: volume.publisher ?? "", year: volume.publishedDate?.firstYear ?? "",
                pages: volume.pageCount.flatMap { $0 > 0 ? String($0) : nil } ?? "",
                summary: volume.description ?? "")
            // Google still answers with http, which iOS refuses.
            let cover = volume.imageLinks?.thumbnail?.replacingOccurrences(of: "http://", with: "https://")
            return OnlineBook(
                id: "google.\(item.id ?? details.title)", details: details,
                isbn: volume.industryIdentifiers?.lazy.compactMap { ISBN($0.identifier) }.first,
                coverURL: cover.flatMap(URL.init))
        }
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
        guard
            let entry = (try? JSONDecoder.snakeCase.decode([String: Entry].self, from: data))?.values.first,
            let title = entry.title
        else { return nil }
        return BookDetails(
            title: fullTitle(title, entry.subtitle),
            author: entry.authors?.map(\.name).joined(separator: ", ") ?? "",
            publisher: entry.publishers?.first?.name ?? "", year: entry.publishDate?.firstYear ?? "",
            pages: entry.numberOfPages.map(String.init) ?? "")
    }
}

/// Each result is a work, with the edition that best answers the search inside it.
enum OpenLibrarySearchResponse {
    static let fields = [
        "key", "title", "subtitle", "author_name", "first_publish_year", "cover_i", "editions", "editions.key",
        "editions.title", "editions.subtitle", "editions.isbn", "editions.publisher", "editions.publish_date",
        "editions.cover_i",
    ].joined(separator: ",")

    private struct Response: Decodable { var docs: [Work] }

    private struct Work: Decodable {
        var key: String
        var title, subtitle: String?
        var authorName: [String]?
        var firstPublishYear, coverI: Int?
        var editions: Editions?
    }

    private struct Editions: Decodable { var docs: [Edition] }

    private struct Edition: Decodable {
        var key: String?
        var title, subtitle: String?
        var isbn, publisher, publishDate: OneOrMany?
        var coverI: Int?
    }

    /// The documentation does not promise which fields are lists.
    private struct OneOrMany: Decodable {
        var values: [String]

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            values = try (try? container.decode([String].self)) ?? [container.decode(String.self)]
        }
    }

    static func books(from data: Data) -> [OnlineBook]? {
        guard let response = try? JSONDecoder.snakeCase.decode(Response.self, from: data) else { return nil }
        return response.docs.compactMap { work in
            let edition = work.editions?.docs.first
            guard let title = edition?.title ?? work.title else { return nil }
            let details = BookDetails(
                title: fullTitle(title, edition?.title == nil ? work.subtitle : edition?.subtitle),
                author: work.authorName?.joined(separator: ", ") ?? "",
                publisher: edition?.publisher?.values.first ?? "",
                // The year of the first edition would be wrong for a known later one.
                year: edition == nil
                    ? work.firstPublishYear.map(String.init) ?? ""
                    : edition?.publishDate?.values.first?.firstYear ?? "")
            return OnlineBook(
                id: "openlibrary.\(edition?.key ?? work.key)", details: details,
                isbn: edition?.isbn?.values.lazy.compactMap { ISBN($0) }.first,
                coverURL: (edition?.coverI ?? work.coverI).flatMap {
                    URL(string: "https://covers.openlibrary.org/b/id/\($0)-L.jpg")
                })
        }
    }
}

enum BrasilAPIResponse {
    private struct Entry: Decodable {
        var title: String
        var subtitle, publisher, synopsis: String?
        var authors: [String]?
        var year, pageCount: Int?
    }

    static func details(from data: Data) -> BookDetails? {
        guard let entry = try? JSONDecoder.snakeCase.decode(Entry.self, from: data) else { return nil }
        return BookDetails(
            title: fullTitle(entry.title, entry.subtitle), author: entry.authors?.joined(separator: ", ") ?? "",
            publisher: entry.publisher ?? "", year: entry.year.map(String.init) ?? "",
            pages: entry.pageCount.flatMap { $0 > 0 ? String($0) : nil } ?? "", summary: entry.synopsis ?? "")
    }
}

private func fullTitle(_ title: String, _ subtitle: String?) -> String {
    [title, subtitle].compactMap { $0?.trimmed }.filter { !$0.isEmpty }.joined(separator: ": ")
}

extension JSONDecoder {
    fileprivate static var snakeCase: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }
}

extension String {
    /// "June 2004" → "2004".
    fileprivate var firstYear: String? { firstMatch(of: /\d{4}/).map { String($0.output) } }
}
