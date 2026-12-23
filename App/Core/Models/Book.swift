import Foundation

struct Book: SyncedRecord {
    static let kind = RecordKind.book

    var id: String
    var updatedAt = Date()

    var title: String
    var author = ""
    var publisher = ""
    var year = ""
    var pages = ""
    var isbn = ""
    var summary = ""
    var isAnglican = false
    var addedAt = Date()

    /// Stable number that picks the typeface, colour and size of the drawn spine.
    var artSeed: Int
    /// Number of the cover bundled with the app, when there is one.
    var bundledCover: Int?
    /// Cover photographed by the user or downloaded by ISBN.
    var coverPhotoID: String?
    /// Background, text and accent colours in hexadecimal, when the real ones are known.
    var spineColors: [String]?
    /// Real spine, cut from the photo of the shelf and standing up. Without it, the spine is drawn.
    var spinePhotoID: String?
    /// Spine measurements read from the shelf photo, as fractions of the shelf width and height.
    var measuredThickness: Double?
    var measuredHeight: Double?
    /// Thickness of the book divided by its height, when all of its spine could be measured.
    var measuredProportion: Double?

    /// Confirmed spot. `nil` until someone photographs the shelf or picks the spot.
    var placement: Placement?
    /// Provisional spot, used only to fill the drawing of shelves nobody has checked yet.
    var suggestedPlacement: Placement?
    var rarity: Rarity?
}

extension Book {
    init(title: String, author: String = "") {
        self.init(id: Self.kind.makeID(), title: title, author: author, artSeed: Int.random(in: 1_000...999_999))
    }

    var hasCover: Bool { coverPhotoID != nil || bundledCover != nil }
    var isRare: Bool { rarity != nil }
    var isPlaced: Bool { placement != nil }
    var authorOrPlaceholder: String { author.isEmpty ? "Autor não informado" : author }

    /// First name in the author list: "Neil Gaiman, Terry Pratchett" → "Neil Gaiman".
    var mainAuthor: String {
        author.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
    }

    /// Without the subtitle, for spines and lists.
    var shortTitle: String { BookTitle.short(title, author: author) }

    var photoIDs: [String] { [coverPhotoID, spinePhotoID, rarity?.photoID].compactMap { $0 } }
}

struct Placement: Codable, Hashable {
    var shelf: ShelfID
    /// Left to right. Fractional so a book can be inserted between two others without touching them.
    var order: Double
    var isLyingFlat = false
}
