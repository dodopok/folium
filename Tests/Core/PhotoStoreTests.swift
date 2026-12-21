import Testing
import UIKit

@testable import Folium

struct PhotoStoreTests {
    private let photos = PhotoStore(directory: TestSupport.temporaryDirectory())

    @Test func `saves, reduces and deletes`() throws {
        let id = try #require(photos.save(TestSupport.image(size: CGSize(width: 3000, height: 1500))))
        let saved = try #require(UIImage(contentsOfFile: photos.url(for: id).path))
        #expect(saved.pixelSize == CGSize(width: 1400, height: 700))
        photos.delete(id)
        #expect(!FileManager.default.fileExists(atPath: photos.url(for: id).path))
    }

    @Test func `knows the proportion of a cover without loading it`() throws {
        var book = Book.sample("1")
        #expect(photos.coverProportion(of: book) == nil)
        book.coverPhotoID = photos.save(TestSupport.image(size: CGSize(width: 200, height: 300)))
        #expect(photos.coverProportion(of: book) == 1.5)
    }

    @Test func `a photo from the other phone never replaces a local one`() throws {
        let id = try #require(photos.save(TestSupport.image()))
        let before = try Data(contentsOf: photos.url(for: id))
        let other = TestSupport.temporaryDirectory().appendingPathComponent("other.jpg")
        try Data([1]).write(to: other)
        photos.importFile(at: other, id: id)
        #expect(try Data(contentsOf: photos.url(for: id)) == before)
        photos.importFile(at: other, id: "new")
        #expect(try Data(contentsOf: photos.url(for: "new")) == Data([1]))
    }
}
