import Testing
import UIKit

@testable import Folium

/// From the photo to the books, with the real text recognition.
struct ShelfReadingTests {
    private static let library = [
        Book.sample("1", "O Jardim das Marés", author: "Lia Prado"),
        .sample("2", "História das Ferrovias", author: "Caio Nunes"),
        .sample("3", "A Casa do Relojoeiro", author: "Rute Salles"),
        .sample("4", "Montanhas de Papel", author: "Davi Moura"),
    ]

    @Test func `reads spines printed in both directions, in shelf order`() async throws {
        let photo = DrawnShelf.photo([
            .init(title: "História das Ferrovias", direction: .bottomToTop, color: .brown),
            .init(title: "Montanhas de Papel", direction: .topToBottom, color: .darkGray),
            .init(title: "O JARDIM DAS MARÉS", direction: .bottomToTop, color: .systemRed),
            .init(title: "A CASA DO RELOJOEIRO", direction: .topToBottom, color: .systemBlue),
        ])
        let spines = try await OnDeviceRecognizer().spines(in: photo)
        let scan = ShelfScan(shelf: ShelfID("B4"), photo: photo, spines: spines, library: Self.library)
        #expect(scan.items.map { $0.matchedBook?.id } == ["book.2", "book.4", "book.1", "book.3"])
        #expect(scan.items.map(\.spine.direction) == [.bottomToTop, .topToBottom, .bottomToTop, .topToBottom])
    }

    @Test func `a photo without text has no spines`() async throws {
        #expect(try await OnDeviceRecognizer().spines(in: TestSupport.image()).isEmpty)
    }
}
