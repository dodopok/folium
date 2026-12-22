import UIKit

/// A book proposed after a photo, a barcode or a search. The user always confirms it.
struct BookProposal: Identifiable {
    enum Match: Equatable {
        /// It is this book of the library.
        case owned
        /// Looks like this book of the library, but it could be another one.
        case maybeOwned
        case new
    }

    let id = UUID()
    /// The book of the library, or a draft for a new one.
    var book: Book
    var match: Match
    /// Straightened cover from the photo, or the one downloaded from the internet.
    var cover: UIImage?
}

/// Finds out which book is in a photo, looking first at the library itself.
@MainActor
struct BookIdentifier {
    let library: LibraryStore
    let recognizer: any Recognizer
    let metadata: any BookMetadataService

    /// `nil` when nothing in the photo looks like a book.
    func identify(_ photo: UIImage) async throws -> BookProposal? {
        if let isbn = await BarcodeReader.isbn(in: photo) { return await identify(isbn) }
        async let cover = CoverExtractor.cover(in: photo)
        guard let recognized = try await recognizer.book(in: photo) else { return nil }
        return await proposal(for: recognized, cover: cover)
    }

    func identify(_ isbn: ISBN) async -> BookProposal {
        if let owned = library.books.first(where: { ISBN($0.isbn) == isbn }) {
            return BookProposal(book: owned, match: .owned)
        }
        let details = await metadata.details(for: isbn)
        var draft = Book(title: details?.title ?? "", author: details?.author ?? "")
        draft.isbn = isbn.value
        if let details { draft.fillGaps(with: details) }
        // Libib has books without an ISBN, so the title may still be there.
        let match = TitleMatcher(library.books).bestMatch(title: draft.title, author: draft.author)
        if let match, match.confidence == .certain { return BookProposal(book: match.book, match: .maybeOwned) }
        return BookProposal(book: draft, match: .new, cover: await metadata.cover(for: isbn))
    }

    /// Books on the internet that are not in the library yet.
    func search(_ query: String) async throws -> [OnlineBook] {
        let owned = Set(library.books.compactMap { ISBN($0.isbn) })
        return try await metadata.search(query).filter { book in book.isbn.map { !owned.contains($0) } ?? true }
    }

    /// The user already picked this one, so it is never taken for a similar book of the library.
    func proposal(for online: OnlineBook) async -> BookProposal {
        async let cover = metadata.cover(for: online)
        var draft = Book(title: online.details.title, author: online.details.author)
        draft.fillGaps(with: online.details)
        if let isbn = online.isbn {
            draft.isbn = isbn.value
            // A search says less about each book than its own page does.
            if let details = await metadata.details(for: isbn) { draft.fillGaps(with: details) }
        }
        return BookProposal(book: draft, match: .new, cover: await cover)
    }

    private func proposal(for recognized: RecognizedBook, cover: UIImage?) async -> BookProposal {
        if let isbn = ISBN(recognized.isbn), let owned = library.books.first(where: { ISBN($0.isbn) == isbn }) {
            return BookProposal(book: owned, match: .owned, cover: cover)
        }
        if let match = TitleMatcher(library.books).bestMatch(for: recognized) {
            return BookProposal(
                book: match.book, match: match.confidence == .certain ? .owned : .maybeOwned, cover: cover)
        }
        return BookProposal(book: await draft(from: recognized), match: .new, cover: cover)
    }

    private func draft(from recognized: RecognizedBook) async -> Book {
        var draft = Book(title: recognized.fullTitle, author: recognized.author)
        draft.publisher = recognized.publisher
        draft.year = recognized.year
        draft.isbn = recognized.isbn
        if let isbn = ISBN(recognized.isbn), let details = await metadata.details(for: isbn) {
            draft.fillGaps(with: details)
        }
        return draft
    }
}

extension TitleMatcher {
    /// Uses the title when it was told apart, and everything that was read otherwise.
    func bestMatch(for recognized: RecognizedBook, excluding: Set<String> = []) -> Match? {
        let byTitle = bestMatch(
            title: recognized.title, author: recognized.author,
            nearbyText: recognized.author.isEmpty ? recognized.textBesidesTitle : "", excluding: excluding)
        guard !recognized.transcript.isEmpty else { return byTitle }
        let byText = bestMatch(inText: recognized.transcript, excluding: excluding)
        return [byTitle, byText].compactMap { $0 }.max { $0.score < $1.score }
    }
}

extension RecognizedBook {
    /// The author is somewhere in here when it was not told apart.
    fileprivate var textBesidesTitle: String {
        let titleWords = Set(TitleMatcher.words(title))
        return TitleMatcher.words(transcript).filter { !titleWords.contains($0) }.joined(separator: " ")
    }
}

extension Book {
    /// Completes what is missing without replacing what is already known.
    mutating func fillGaps(with details: BookDetails) {
        func fill(_ field: WritableKeyPath<Book, String>, _ value: String) {
            if self[keyPath: field].isEmpty { self[keyPath: field] = value }
        }
        fill(\.title, details.title)
        fill(\.author, details.author)
        fill(\.publisher, details.publisher)
        fill(\.year, details.year)
        fill(\.pages, details.pages)
        fill(\.summary, details.summary)
    }
}
