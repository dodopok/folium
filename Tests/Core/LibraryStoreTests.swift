import Foundation
import Testing

@testable import Folium

@MainActor
struct LibraryStoreTests {
    @Test func `saving adds, updates and queues for iCloud`() {
        let store = TestSupport.store()
        let sync = SyncSpy()
        store.sync = sync
        var book = Book.sample("1", "Rascunho")
        store.save(book)
        book.title = "Definitivo"
        store.save(book)
        #expect(store.books.map(\.title) == ["Definitivo"])
        #expect(store.search("definitivo").count == 1)
        #expect(sync.saves == ["book.1", "book.1"])
    }

    @Test func `deleting also removes the photos`() throws {
        let store = TestSupport.store()
        let sync = SyncSpy()
        store.sync = sync
        var book = Book.sample("1")
        let photo = try #require(store.addPhoto(TestSupport.image()))
        book.coverPhotoID = photo
        store.save(book)
        store.delete(book.id)
        #expect(store.books.isEmpty)
        #expect(store.search("livro").isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.photos.url(for: photo).path))
        #expect(sync.deletions == ["book.1", "photo.\(photo)"])
    }

    @Test func `a new spine photo replaces the one before`() throws {
        let store = TestSupport.store([.sample("1")])
        let sync = SyncSpy()
        store.sync = sync
        var book = try #require(store.book("book.1"))
        store.setSpinePhoto(TestSupport.image(.blue), of: &book)
        let first = try #require(book.spinePhotoID)
        store.setSpinePhoto(TestSupport.image(.red), of: &book)
        store.save(book)
        #expect(!FileManager.default.fileExists(atPath: store.photos.url(for: first).path))
        #expect(sync.deletions == ["photo.\(first)"])
        #expect(store.photos.hasSpine(of: book))
        #expect(store.allRecordIDs.contains("photo.\(book.spinePhotoID!)"))
        #expect(book.spineColors != nil)

        store.removeSpinePhoto(of: book.id)
        #expect(store.book(book.id)?.spinePhotoID == nil)
        #expect(!store.photos.hasSpine(of: book))
    }

    @Test func `prominent authors need four books`() {
        let books =
            (0..<5).map { Book.sample("a\($0)", author: "Ana Lima, Outro Nome") }
            + (0..<4).map { Book.sample("b\($0)", author: "Bruno Reis") }
            + (0..<3).map { Book.sample("c\($0)", author: "Caio Melo") }
        #expect(TestSupport.store(books).prominentAuthors.map(\.name) == ["Ana Lima", "Bruno Reis"])
    }

    @Test func `renaming ignores empty names`() {
        let store = TestSupport.store()
        store.rename(to: "  Casa da Ana ")
        store.rename(to: "   ")
        #expect(store.info.name == "Casa da Ana")
    }

    @Test func `the layout follows changes`() {
        let store = TestSupport.store([.sample("1", suggestedShelf: "C1")])
        #expect(store.layout.shelf(of: "book.1") == ShelfID("C1"))
        store.place("book.1", on: ShelfID("D3"))
        #expect(store.layout.shelf(of: "book.1") == ShelfID("D3"))
    }

    @Test func `survives closing and opening the app`() {
        let directory = TestSupport.temporaryDirectory()
        let storage = FileLibraryStorage(directory: directory)
        let first = LibraryStore(storage: storage, profile: TestSupport.profile())
        #expect(!first.isOpen)
        first.openEmptyLibrary()
        first.save(Book.sample("1", "Guardado"))
        first.saveNow()
        storage.flush()
        let second = LibraryStore(storage: FileLibraryStorage(directory: directory), profile: TestSupport.profile())
        #expect(second.isOpen)
        #expect(second.books.map(\.title) == ["Guardado"])
    }

    @Test func `keeps a copy of a file it cannot read`() throws {
        let directory = TestSupport.temporaryDirectory()
        try Data("não é json".utf8).write(to: directory.appendingPathComponent("library.json"))
        #expect(FileLibraryStorage(directory: directory).load() == nil)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(files.contains { $0.hasPrefix("library-unreadable") })
    }
}

@MainActor
struct PlacementTests {
    private func shelf(_ count: Int, on shelf: String = "C2") -> [Book] {
        (0..<count).map { .sample("\($0)", shelf: shelf, order: Double($0)) }
    }

    @Test func `inserts between two books without moving the others`() {
        let store = TestSupport.store(shelf(3) + [.sample("new")])
        store.place("book.new", on: ShelfID("C2"), at: 1)
        #expect(store.placedBooks(on: ShelfID("C2")).map(\.id) == ["book.0", "book.new", "book.1", "book.2"])
    }

    @Test func `inserts at both ends`() {
        let store = TestSupport.store(shelf(2) + [.sample("first"), .sample("last")])
        store.place("book.first", on: ShelfID("C2"), at: 0)
        store.place("book.last", on: ShelfID("C2"))
        #expect(
            store.placedBooks(on: ShelfID("C2")).map(\.id) == ["book.first", "book.0", "book.1", "book.last"])
    }

    @Test func `moving inside the same shelf ignores the book itself`() {
        let store = TestSupport.store(shelf(3))
        store.place("book.2", on: ShelfID("C2"), at: 0)
        #expect(store.placedBooks(on: ShelfID("C2")).map(\.id) == ["book.2", "book.0", "book.1"])
    }

    @Test func `placing writes a line in the activity list`() {
        let store = TestSupport.store([.sample("1", "Ortodoxia")])
        store.place("book.1", on: ShelfID("D4"))
        #expect(store.activities.first?.predicate == "guardou Ortodoxia na D4")
        #expect(store.activities.first?.personName == "Ana")
    }

    @Test func `confirming a shelf follows the photo and frees what is missing`() {
        let store = TestSupport.store(shelf(3) + [.sample("other", shelf: "D1")])
        let readings = [
            ShelfReading(book: store.book("book.other")!), ShelfReading(book: store.book("book.0")!, isLyingFlat: true),
        ]
        #expect(store.booksMissing(from: readings, on: ShelfID("C2")).map(\.id) == ["book.1", "book.2"])
        store.confirm(ShelfID("C2"), with: readings, photoID: "photo-1", keepsMissing: false)
        #expect(store.placedBooks(on: ShelfID("C2")).map(\.id) == ["book.other", "book.0"])
        #expect(store.book("book.1")?.placement == nil)
        #expect(store.shelf(ShelfID("C2")).isConfirmed)
        #expect(store.shelf(ShelfID("C2")).photoID == "photo-1")
        #expect(store.confirmedShelves == [ShelfID("C2")])
    }

    @Test func `books missing from the photo can stay beside their old neighbours`() {
        let store = TestSupport.store(
            shelf(4) + [.sample("flat", shelf: "C2", order: 9, isLyingFlat: true), .sample("new")])
        let readings = ["book.1", "book.new", "book.3"].map { ShelfReading(book: store.book($0)!) }
        store.confirm(ShelfID("C2"), with: readings, photoID: nil, keepsMissing: true)
        #expect(
            store.placedBooks(on: ShelfID("C2")).map(\.id)
                == ["book.0", "book.1", "book.2", "book.new", "book.3", "book.flat"])
        #expect(store.book("book.flat")?.placement?.isLyingFlat == true)
        #expect(store.activities.first?.predicate == "conferiu a prateleira C2, com 6 livros")
    }

    @Test func `suggests the author's shelf, then the subject, then the emptiest`() {
        let store = TestSupport.store([
            .sample("1", author: "Ana Lima", shelf: "B2"), .sample("2", author: "Ana Lima", shelf: "B2"),
            .sample("3", author: "Ana Lima", shelf: "C3"), .sample("4", isAnglican: true, shelf: "D1"),
        ])
        #expect(store.suggestPlacement(for: .sample("n", author: "ana lima")).shelf == ShelfID("B2"))
        #expect(store.suggestPlacement(for: .sample("n", isAnglican: true)).shelf == ShelfID("D1"))
        #expect(store.suggestPlacement(for: .sample("n", suggestedShelf: "A3")).shelf == ShelfID("A3"))
        #expect(store.suggestPlacement(for: .sample("n")).reason == "Prateleira com mais espaço")
    }
}

@MainActor
struct ComicTests {
    @Test func `completes the collection and counts duplicates`() {
        let store = TestSupport.store()
        #expect(store.addComic(series: MonicaJovem.series, number: 1, cover: nil) == .added)
        #expect(store.addComic(series: MonicaJovem.series, number: 1, cover: nil) == .duplicate)
        #expect(store.monicaJovemIssues[1]?.duplicates == 1)
        #expect(store.missingMonicaJovemIssues.count == 99)
        #expect(store.missingMonicaJovemIssues.first == 2)
    }

    @Test func `undo takes back only the last copy`() {
        let store = TestSupport.store()
        store.addComic(series: "Cebolinha", number: 5, cover: nil)
        store.addComic(series: "Cebolinha", number: 5, cover: nil)
        let id = Comic.makeID(series: "Cebolinha", number: 5)
        store.removeComicCopy(id)
        #expect(store.comic(id)?.duplicates == 0)
        store.removeComicCopy(id)
        #expect(store.comic(id) == nil)
    }

    @Test func `both phones give the same id to the same issue`() {
        #expect(Comic(series: "Mônica", number: 7).id == Comic(series: "MONICA", number: 7).id)
    }

    @Test func `groups the other comics by series`() {
        let store = TestSupport.store(comics: [
            Comic(series: "Cascão", number: 2), Comic(series: "Mônica", number: 9), Comic(series: "Mônica", number: 4),
            Comic(series: MonicaJovem.series, number: 1),
        ])
        #expect(store.classicSeries.map(\.name) == ["Mônica", "Cascão"])
        #expect(store.classicSeries[0].comics.map(\.number) == [4, 9])
    }
}

@MainActor
struct MergeTests {
    private func change(_ record: some SyncedRecord, at seconds: TimeInterval) throws -> LibraryStore.RemoteChange {
        var record = record
        record.updatedAt = Date(timeIntervalSince1970: seconds)
        return .init(kind: type(of: record).kind, payload: try JSONEncoder.folium.encode(record))
    }

    @Test func `the most recent version wins`() throws {
        var local = Book.sample("1", "Local")
        local.updatedAt = Date(timeIntervalSince1970: 100)
        let store = TestSupport.store([local])
        store.merge([try change(Book.sample("1", "Antigo"), at: 50)], deletedIDs: [])
        #expect(store.book("book.1")?.title == "Local")
        store.merge([try change(Book.sample("1", "Novo"), at: 200)], deletedIDs: [])
        #expect(store.book("book.1")?.title == "Novo")
        #expect(store.search("novo").count == 1)
    }

    @Test func `applies deletions and new records without echoing them back`() throws {
        let store = TestSupport.store([.sample("1"), .sample("2")])
        let sync = SyncSpy()
        store.sync = sync
        store.merge([try change(Book.sample("3"), at: 1)], deletedIDs: ["book.1"])
        #expect(store.books.map(\.id) == ["book.2", "book.3"])
        #expect(sync.saves.isEmpty && sync.deletions.isEmpty)
    }

    @Test func `whoever joins receives the library name`() throws {
        let store = TestSupport.store()
        store.merge([try change(LibraryInfo(name: "Biblioteca da Ana"), at: 1)], deletedIDs: [])
        #expect(store.info.name == "Biblioteca da Ana")
    }

    @Test func `every record except photos has a payload`() {
        let store = TestSupport.store([.sample("1")], comics: [Comic(series: "Magali", number: 1)])
        store.place("book.1", on: ShelfID("A1"))
        store.save(BookCollection(name: "Férias"))
        for id in store.allRecordIDs where !id.hasPrefix("photo.") { #expect(store.payload(for: id) != nil) }
        #expect(store.payload(for: "book.unknown") == nil)
        #expect(store.payload(for: "bogus") == nil)
    }
}

struct RarityTests {
    @Test func `summarizes the reasons in a fixed order`() {
        var rarity = Rarity()
        #expect(rarity.summary == "Motivo não informado")
        rarity.toggle(.gift)
        rarity.toggle(.outOfPrint)
        #expect(rarity.summary == "Esgotado, presente")
        #expect(rarity.isPersonal)
        rarity.toggle(.gift)
        #expect(!rarity.isPersonal)
    }
}

struct CSVExporterTests {
    @Test func `escapes quotes and includes the position`() {
        let book = Book.sample("1", "O \"Grande\" Livro, vol. 1", shelf: "C2")
        let layout = BookcaseLayout(books: [book], confirmedShelves: [ShelfID("C2")], comics: [])
        let csv = CSVExporter.export(books: [book], comics: [Comic(series: "Magali", number: 3)], layout: layout)
        let lines = csv.split(separator: "\n")
        #expect(lines.count == 3)
        #expect(lines[1].hasPrefix("\"O \"\"Grande\"\" Livro, vol. 1\""))
        #expect(lines[1].contains("\"C2\",\"1\""))
        #expect(lines[2].hasPrefix("\"Magali 3\""))
    }
}
