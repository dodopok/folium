import Testing
import UIKit

@testable import Folium

struct ShelfScanTests {
    private let library = [
        Book.sample("1", "O Jardim das Marés", author: "Lia Prado"),
        .sample("2", "História das Ferrovias", author: "Caio Nunes"),
        .sample("3", "Montanhas de Papel", author: "Davi Moura"),
    ]

    private func spine(_ title: String, x: CGFloat, alternatives: [RecognizedSpine] = []) -> RecognizedSpine {
        RecognizedSpine(
            box: CGRect(x: x, y: 0.1, width: 0.1, height: 0.8), title: title, alternatives: alternatives)
    }

    private func scan(_ spines: [RecognizedSpine]) -> ShelfScan {
        ShelfScan(
            shelf: ShelfID("B4"), photo: TestSupport.image(size: CGSize(width: 200, height: 100)), spines: spines,
            library: library)
    }

    @Test func `matches each spine and leaves strangers to review`() {
        let scan = scan([spine("Historia das Ferrovias", x: 0), spine("Cozinha do Norte", x: 0.2)])
        #expect(scan.matchedCount == 1)
        #expect(scan.reviewCount == 1)
        #expect(scan.firstToReview?.readText == "Cozinha do Norte")
    }

    @Test func `the same book is never used twice`() {
        let scan = scan([spine("Montanhas de Papel", x: 0), spine("Montanhas de Papel", x: 0.2)])
        #expect(scan.items.compactMap(\.matchedBook?.id) == ["book.3"])
    }

    @Test func `prefers the reading that the library recognizes`() {
        var upsideDown = spine("SEJJAM SEP MIDJAJ O", x: 0)
        upsideDown.direction = .bottomToTop
        upsideDown.alternatives = [spine("O Jardim das Marés", x: 0)]
        let scan = scan([upsideDown])
        #expect(scan.items.first?.matchedBook?.id == "book.1")
        #expect(scan.items.first?.spine.direction == .topToBottom)
    }

    @Test func `confirming a book takes it from the other spine`() {
        var scan = scan([spine("Montanhas de Papel", x: 0), spine("Ilegível", x: 0.2)])
        scan.confirm(library[2], for: scan.items[1].id)
        #expect(scan.items.map { $0.matchedBook?.id } == [nil, "book.3"])
    }

    @Test func `keeps the cover of a book found on the internet`() {
        var scan = scan([spine("Cozinha do Norte", x: 0)])
        let book = Book.sample("9", "Cozinha do Norte")
        scan.confirm(book, cover: TestSupport.image(), for: scan.items[0].id)
        #expect(scan.cover(of: book.id) != nil)
        scan.confirm(library[0], for: scan.items[0].id)
        #expect(scan.cover(of: library[0].id) == nil)
    }

    @Test func `knows when the phone read the photo by itself`() {
        var approximate = spine("Montanhas de Papel", x: 0)
        approximate.isApproximate = true
        #expect(scan([approximate]).isApproximate)
        #expect(!scan([spine("Montanhas de Papel", x: 0)]).isApproximate)
    }

    @Test func `readings keep the order and the proportions of the photo`() {
        let scan = scan([spine("Montanhas de Papel", x: 0), spine("História das Ferrovias", x: 0.2)])
        #expect(scan.readings.map(\.book.id) == ["book.3", "book.2"])
        #expect(scan.readings.allSatisfy { $0.book.measuredHeight == 1 && ($0.book.measuredThickness ?? 0) > 0 })
    }

    @Test func `spines are turned according to the direction of the text`() {
        var upwards = spine("Montanhas de Papel", x: 0.2)
        upwards.direction = .bottomToTop
        let scan = scan([spine("História das Ferrovias", x: 0), upwards])
        #expect(scan.items.map { scan.image(of: $0)?.imageOrientation } == [.left, .right])
    }

    // MARK: - Real spines

    /// Black photo with one leaning spine, white above and red below.
    private static let leaningPhoto = UIImage.drawn(
        size: CGSize(width: 400, height: 400), scale: 1, isOpaque: true
    ) { context in
        UIColor.black.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        context.concatenate(CGAffineTransform(a: 1, b: 0, c: 0.25, d: 1, tx: 0, ty: 0))
        UIColor.white.setFill()
        context.fill(CGRect(x: 100, y: 40, width: 60, height: 160))
        UIColor.red.setFill()
        context.fill(CGRect(x: 100, y: 200, width: 60, height: 160))
    }

    private func leaningSpine(_ title: String = "Montanhas de Papel") -> RecognizedSpine {
        let corners = PhotoCorners([[0.275, 0.1], [0.425, 0.1], [0.625, 0.9], [0.475, 0.9]])
        return RecognizedSpine(box: corners!.bounds, corners: corners, title: title)
    }

    private func leaningScan(_ spine: RecognizedSpine, library: [Book]? = nil) -> ShelfScan {
        ShelfScan(
            shelf: ShelfID("B4"), photo: Self.leaningPhoto, spines: [spine], library: library ?? self.library)
    }

    @Test func `cuts out a leaning spine without its surroundings`() async throws {
        let photo = try #require(await leaningScan(leaningSpine()).spinePhotos()["book.3"])
        #expect(photo.pixelSize.height > photo.pixelSize.width * 4)
        let size = photo.pixelSize
        func color(y: CGFloat) throws -> String? {
            let middle = CGRect(x: size.width * 0.2, y: size.height * y, width: size.width * 0.6, height: 20)
            return SpinePalette.colors(from: try #require(photo.cropped(to: middle)))?.first
        }
        #expect(RGB(hex: try #require(try color(y: 0.1))).green > 0.9)
        #expect(RGB(hex: try #require(try color(y: 0.8))).green < 0.1)
    }

    @Test func `a book lying flat is stored standing up`() async throws {
        var flat = RecognizedSpine(box: CGRect(x: 0.1, y: 0.4, width: 0.8, height: 0.1), title: "Montanhas de Papel")
        flat.corners = PhotoCorners([[0.1, 0.4], [0.9, 0.4], [0.9, 0.5], [0.1, 0.5]])
        flat.isLyingFlat = true
        let scan = leaningScan(flat)
        let photo = try #require(await scan.spinePhotos()["book.3"])
        #expect(photo.size.height > photo.size.width)
        #expect(abs(try #require(scan.readings.first?.book.measuredProportion) - 0.125) < 0.001)
    }

    @Test func `a covered spine keeps what was there before`() async {
        var covered = leaningSpine()
        covered.isCovered = true
        var book = library[2]
        book.spinePhotoID = "before"
        book.measuredProportion = 0.1
        book.spineColors = ["112233"]
        let scan = leaningScan(covered, library: [book])
        #expect(await scan.spinePhotos().isEmpty)
        #expect(scan.readings.first?.book.spinePhotoID == "before")
        #expect(scan.readings.first?.book.measuredProportion == 0.1)
        #expect(scan.readings.first?.book.spineColors == ["112233"])
    }

    @Test func `colours come from the visible part of a covered spine`() throws {
        var covered = leaningSpine()
        covered.isCovered = true
        let colors = try #require(leaningScan(covered).readings.first?.book.spineColors)
        #expect(RGB(hex: colors[0]).green > 0.9, "white above, red below, black around")
    }

    @Test func `without corners there is no real spine`() async {
        #expect(await scan([spine("Montanhas de Papel", x: 0)]).spinePhotos().isEmpty)
    }

    @Test func `corners that do not outline anything are refused`() {
        #expect(PhotoCorners([[0, 0], [1, 0], [1, 1], [0, 1]]) != nil)
        #expect(PhotoCorners([[1, 0], [0, 0], [0, 1], [1, 1]]) == nil, "mirrored")
        #expect(PhotoCorners([[0, 0], [1, 1], [1, 0], [0, 1]]) == nil, "crossed")
        #expect(PhotoCorners([[0, 0], [0, 0], [0, 1], [0, 1]]) == nil, "no width")
        #expect(PhotoCorners([[0, 0], [1, 0], [1, 1]]) == nil)
    }
}
