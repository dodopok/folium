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
}
