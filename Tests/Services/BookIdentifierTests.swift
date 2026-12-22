import Testing
import UIKit

@testable import Folium

@MainActor
struct BookIdentifierTests {
    private let store = TestSupport.store([
        .sample("1", "O Jardim das Marés", author: "Lia Prado", isbn: "9788535902778"),
        .sample("2", "História das Ferrovias", author: "Caio Nunes"),
    ])

    private func identifier(_ book: RecognizedBook? = nil, details: BookDetails? = nil) -> BookIdentifier {
        BookIdentifier(library: store, recognizer: StubRecognizer(book: book), metadata: StubMetadata(details: details))
    }

    @Test func `an ISBN of the library is the book itself`() async throws {
        let proposal = await identifier().identify(try #require(ISBN("978-85-359-0277-8")))
        #expect(proposal.match == .owned)
        #expect(proposal.book.id == "book.1")
    }

    @Test func `an ISBN whose title is already in the library asks first`() async throws {
        let details = BookDetails(title: "História das Ferrovias", author: "Caio Nunes")
        let proposal = await identifier(details: details).identify(try #require(ISBN("9788573253955")))
        #expect(proposal.match == .maybeOwned)
        #expect(proposal.book.id == "book.2")
    }

    @Test func `a new ISBN brings the details`() async throws {
        let details = BookDetails(title: "Cozinha do Norte", author: "Ana Reis", year: "2010", pages: "320")
        let proposal = await identifier(details: details).identify(try #require(ISBN("9788573253955")))
        #expect(proposal.match == .new)
        #expect(proposal.book.title == "Cozinha do Norte")
        #expect(proposal.book.pages == "320")
        #expect(proposal.book.isbn == "9788573253955")
    }

    @Test func `a cover is looked up in the library first`() async throws {
        let recognized = RecognizedBook(title: "Historia das ferrovias", author: "C. Nunes", confidence: .high)
        let proposal = try await identifier(recognized).identify(TestSupport.image())
        #expect(proposal?.match == .owned)
        #expect(proposal?.book.id == "book.2")
    }

    @Test func `an unknown cover becomes a draft`() async throws {
        let recognized = RecognizedBook(title: "Cozinha do Norte", subtitle: "Receitas", author: "Ana Reis")
        let proposal = try await identifier(recognized).identify(TestSupport.image())
        #expect(proposal?.match == .new)
        #expect(proposal?.book.title == "Cozinha do Norte: Receitas")
    }

    @Test func `the rest of the cover tells similar titles apart`() {
        let matcher = TitleMatcher([.sample("1", "A Cozinha", author: "Bruno Lima")])
        func match(_ transcript: String) -> TitleMatcher.Match? {
            matcher.bestMatch(for: RecognizedBook(title: "Cozinha do Norte", transcript: transcript))
        }
        #expect(match("COZINHA DO NORTE Ana Reis") == nil)
        #expect(match("COZINHA DO NORTE Bruno Lima") != nil)
    }

    @Test func `a photo without a book proposes nothing`() async throws {
        #expect(try await identifier().identify(TestSupport.image()) == nil)
    }

    private func spine(
        _ title: String, x: Double, isCovered: Bool = false, isApproximate: Bool = false
    ) -> RecognizedSpine {
        let corners = PhotoCorners([[x, 0.1], [x + 0.2, 0.1], [x + 0.2, 0.9], [x, 0.9]])!
        return RecognizedSpine(
            box: corners.bounds, corners: corners, isCovered: isCovered, title: title, isApproximate: isApproximate)
    }

    private func findSpine(among spines: [RecognizedSpine]) async throws -> RecognizedSpine {
        let identifier = BookIdentifier(
            library: store, recognizer: StubRecognizer(spines: spines), metadata: StubMetadata())
        return try await identifier.spine(of: try #require(store.book("book.2")), in: TestSupport.image())
    }

    @Test func `finds the spine of a book among its neighbours`() async throws {
        let ferrovias = spine("História das Ferrovias", x: 0.1)
        #expect(try await findSpine(among: [ferrovias, spine("O Jardim das Marés", x: 0.4)]) == ferrovias)
        let unreadable = spine("", x: 0.4)
        #expect(try await findSpine(among: [spine("O Jardim das Marés", x: 0.1), unreadable]) == unreadable)
    }

    @Test func `says why a spine could not be used`() async {
        await #expect(throws: SpinePhotoFailure.notFound) { try await findSpine(among: []) }
        await #expect(throws: SpinePhotoFailure.incomplete) {
            try await findSpine(among: [spine("História das Ferrovias", x: 0.1, isCovered: true)])
        }
        await #expect(throws: SpinePhotoFailure.serverUnavailable) {
            try await findSpine(among: [spine("História das Ferrovias", x: 0.1, isApproximate: true)])
        }
    }

    @Test func `the internet only shows books that are not in the library`() async throws {
        let owned = OnlineBook(id: "1", details: BookDetails(title: "O Jardim das Marés"), isbn: ISBN("9788535902778"))
        let other = OnlineBook(id: "2", details: BookDetails(title: "O Jardim"), isbn: ISBN("9788573253955"))
        let unnumbered = OnlineBook(id: "3", details: BookDetails(title: "O Jardim de Inverno"))
        let identifier = BookIdentifier(
            library: store, recognizer: StubRecognizer(), metadata: StubMetadata(results: [owned, other, unnumbered]))
        #expect(try await identifier.search("o jardim").map(\.id) == ["2", "3"])
    }

    @Test func `a book picked on the internet is new, complete and has a cover`() async {
        // Same title as a book of the library, but another edition that the user picked.
        let online = OnlineBook(
            id: "1", details: BookDetails(title: "História das Ferrovias", author: "Caio Nunes", year: "2020"),
            isbn: ISBN("9788573253955"))
        let metadata = StubMetadata(
            details: BookDetails(title: "Outro", year: "1990", pages: "320"), cover: TestSupport.image())
        let proposal = await BookIdentifier(library: store, recognizer: StubRecognizer(), metadata: metadata)
            .proposal(for: online)
        #expect(proposal.match == .new)
        #expect(proposal.book.title == "História das Ferrovias")
        #expect(proposal.book.year == "2020")
        #expect(proposal.book.pages == "320")
        #expect(proposal.book.isbn == "9788573253955")
        #expect(proposal.cover != nil)
    }
}
