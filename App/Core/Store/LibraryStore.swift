import Foundation
import Observation
import UIKit

/// Receives the ids of records that changed on this phone, to send them to iCloud.
@MainActor
protocol LibrarySyncing: AnyObject {
    func enqueueSaves(_ recordIDs: [String])
    func enqueueDeletions(_ recordIDs: [String])
}

/// The whole library in memory. Every change goes through here: it is saved to disk and queued for iCloud.
@MainActor @Observable
final class LibraryStore {
    private(set) var info = LibraryInfo()
    private(set) var isOpen = false
    /// Grows with every change. The bookcase uses it to know when to redraw.
    private(set) var revision = 0
    /// Grows when photos arrive after the records that use them.
    private(set) var photosRevision = 0

    private var bookTable = RecordTable<Book>()
    private var comicTable = RecordTable<Comic>()
    private var shelfTable = RecordTable<ShelfRecord>()
    private var collectionTable = RecordTable<BookCollection>()
    private var activityTable = RecordTable<Activity>()

    @ObservationIgnored weak var sync: (any LibrarySyncing)?
    @ObservationIgnored let photos: PhotoStore
    @ObservationIgnored let profile: UserProfile
    @ObservationIgnored private let storage: any LibraryStorage
    @ObservationIgnored private var searchIndex = BookSearchIndex()
    @ObservationIgnored private var cachedLayout: (revision: Int, layout: BookcaseLayout)?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    private static let maximumStoredActivities = 200

    init(
        storage: any LibraryStorage = FileLibraryStorage(), photos: PhotoStore = .shared,
        profile: UserProfile = .current
    ) {
        self.storage = storage
        self.photos = photos
        self.profile = profile
        if let snapshot = storage.load() { open(snapshot) }
    }

    // MARK: - Opening

    /// Creates the library on the first phone, with the catalogue that ships with the app.
    func createLibrary(from seed: SeedLibrary = .bundled) {
        open(seed.snapshot)
        scheduleSave()
        sync?.enqueueSaves(allRecordIDs)
    }

    /// Used by whoever joins through an invitation: starts empty and fills up from iCloud.
    func openEmptyLibrary() {
        open(LibrarySnapshot())
        scheduleSave()
    }

    private func open(_ snapshot: LibrarySnapshot) {
        info = snapshot.info
        bookTable = RecordTable(snapshot.books)
        comicTable = RecordTable(snapshot.comics)
        shelfTable = RecordTable(snapshot.shelves)
        collectionTable = RecordTable(snapshot.collections)
        activityTable = RecordTable(snapshot.activities)
        searchIndex = BookSearchIndex(snapshot.books)
        isOpen = true
        revision += 1
    }

    // MARK: - Reading

    var books: [Book] { bookTable.all }
    var comics: [Comic] { comicTable.all }
    var collections: [BookCollection] { collectionTable.all }
    var activities: [Activity] { activityTable.all.sorted { $0.updatedAt > $1.updatedAt } }

    func book(_ id: String) -> Book? { bookTable[id] }
    func comic(_ id: String) -> Comic? { comicTable[id] }
    func collection(_ id: String) -> BookCollection? { collectionTable[id] }

    func shelf(_ shelf: ShelfID) -> ShelfRecord {
        shelfTable[RecordKind.shelf.makeID(shelf.rawValue)] ?? ShelfRecord(shelf)
    }

    var confirmedShelves: Set<ShelfID> { Set(shelfTable.all.filter(\.isConfirmed).map(\.shelf)) }
    var rareBooks: [Book] { books.filter(\.isRare) }
    var anglicanBooks: [Book] { books.filter(\.isAnglican) }

    /// Authors with enough books to deserve a shortcut, most frequent first.
    var prominentAuthors: [(name: String, count: Int)] {
        let minimumBooks = 4
        return Dictionary(grouping: books.map(\.mainAuthor).filter { !$0.isEmpty }, by: { $0 })
            .map { (name: $0.key, count: $0.value.count) }
            .filter { $0.count >= minimumBooks }
            .sorted { ($1.count, $0.name) < ($0.count, $1.name) }
    }

    func search(_ query: String) -> [Book] {
        _ = revision
        return searchIndex.search(query, in: books)
    }

    var layout: BookcaseLayout {
        if let cachedLayout, cachedLayout.revision == revision { return cachedLayout.layout }
        let layout = BookcaseLayout(books: books, confirmedShelves: confirmedShelves, comics: comics)
        cachedLayout = (revision, layout)
        return layout
    }

    // MARK: - Writing

    func save(_ book: Book) {
        bookTable.upsert(stamped(book))
        searchIndex.update(book)
        recordChanged(book.id)
    }

    func save(_ comic: Comic) {
        comicTable.upsert(stamped(comic))
        recordChanged(comic.id)
    }

    func save(_ collection: BookCollection) {
        collectionTable.upsert(stamped(collection))
        recordChanged(collection.id)
    }

    func save(_ shelf: ShelfRecord) {
        shelfTable.upsert(stamped(shelf))
        recordChanged(shelf.id)
    }

    func rename(to name: String) {
        guard !name.trimmed.isEmpty else { return }
        info.name = name.trimmed
        info.updatedAt = Date()
        recordChanged(info.id)
    }

    /// Adds a line to the activity list: "guardou Anglican Identities na D4".
    func log(_ predicate: String) {
        let activity = Activity(personID: profile.id, personName: profile.name, predicate: predicate)
        activityTable.upsert(activity)
        recordChanged(activity.id)
    }

    func delete(_ id: String) {
        let photoIDs = book(id)?.photoIDs ?? comic(id)?.coverPhotoID.map { [$0] } ?? []
        photoIDs.forEach(photos.delete)
        remove([id])
        scheduleSave()
        sync?.enqueueDeletions([id] + photoIDs.map { RecordKind.photo.makeID($0) })
    }

    /// Stores the photo on disk and queues it for iCloud.
    func addPhoto(_ image: UIImage, longestSide: CGFloat = 1400) -> String? {
        guard let id = photos.save(image, longestSide: longestSide) else { return nil }
        sync?.enqueueSaves([RecordKind.photo.makeID(id)])
        return id
    }

    func deletePhoto(_ id: String) {
        photos.delete(id)
        sync?.enqueueDeletions([RecordKind.photo.makeID(id)])
    }

    /// Longest side of a stored spine: sharp with the bookcase at its closest, and still a small file.
    private static let spineLongestSide: CGFloat = 900

    /// Stores the real spine and takes its colours. The book still has to be saved.
    func setSpinePhoto(_ image: UIImage, of book: inout Book) {
        guard let id = addPhoto(image, longestSide: Self.spineLongestSide) else { return }
        if let previous = book.spinePhotoID { deletePhoto(previous) }
        book.spinePhotoID = id
        book.spineColors = SpinePalette.colors(from: image) ?? book.spineColors
    }

    /// Goes back to the drawn spine.
    func removeSpinePhoto(of bookID: String) {
        guard var book = book(bookID), let photoID = book.spinePhotoID else { return }
        deletePhoto(photoID)
        book.spinePhotoID = nil
        save(book)
    }

    /// Photos that arrived from the other phone.
    func importPhotos(_ files: [(id: String, file: URL)]) {
        guard !files.isEmpty else { return }
        for (id, file) in files { photos.importFile(at: file, id: id) }
        photosRevision += 1
        revision += 1
    }

    private func stamped<Record: SyncedRecord>(_ record: Record) -> Record {
        var record = record
        record.updatedAt = Date()
        return record
    }

    private func recordChanged(_ id: String) {
        scheduleSave()
        sync?.enqueueSaves([id])
    }

    private func remove(_ ids: Set<String>) {
        bookTable.remove(ids)
        comicTable.remove(ids)
        collectionTable.remove(ids)
        ids.forEach { searchIndex.remove(id: $0) }
    }

    // MARK: - Saving

    var snapshot: LibrarySnapshot {
        LibrarySnapshot(
            info: info, books: books, comics: comics, shelves: shelfTable.all, collections: collections,
            activities: Array(activities.prefix(Self.maximumStoredActivities))
        )
    }

    /// Groups quick changes into one write.
    private func scheduleSave() {
        revision += 1
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        guard isOpen else { return }
        storage.save(snapshot)
    }

    // MARK: - iCloud

    /// Every record that belongs in iCloud, photos included.
    var allRecordIDs: [String] {
        let photoIDs =
            books.flatMap(\.photoIDs) + comics.compactMap(\.coverPhotoID) + shelfTable.all.compactMap(\.photoID)
        return [info.id] + books.map(\.id) + comics.map(\.id) + shelfTable.all.map(\.id) + collections.map(\.id)
            + activityTable.all.map(\.id) + photoIDs.map { RecordKind.photo.makeID($0) }
    }

    /// JSON of one record, or `nil` when it no longer exists on this phone.
    func payload(for id: String) -> Data? {
        func encode(_ record: (some SyncedRecord)?) -> Data? { record.flatMap { try? JSONEncoder.folium.encode($0) } }
        switch RecordKind(recordID: id) {
        case .library: return encode(info)
        case .book: return encode(bookTable[id])
        case .comic: return encode(comicTable[id])
        case .shelf: return encode(shelfTable[id])
        case .collection: return encode(collectionTable[id])
        case .activity: return encode(activityTable[id])
        case .photo, nil: return nil
        }
    }

    struct RemoteChange {
        var kind: RecordKind
        var payload: Data
    }

    /// Applies what changed on the other phone. The most recent version of each record wins.
    func merge(_ changes: [RemoteChange], deletedIDs: [String]) {
        guard !changes.isEmpty || !deletedIDs.isEmpty else { return }
        for change in changes { merge(change) }
        remove(Set(deletedIDs))
        searchIndex = BookSearchIndex(books)
        scheduleSave()
    }

    private func merge(_ change: RemoteChange) {
        func decode<Record: SyncedRecord>(_ type: Record.Type) -> Record? {
            try? JSONDecoder.folium.decode(type, from: change.payload)
        }
        switch change.kind {
        case .book: decode(Book.self).map { bookTable.merge($0) }
        case .comic: decode(Comic.self).map { comicTable.merge($0) }
        case .shelf: decode(ShelfRecord.self).map { shelfTable.merge($0) }
        case .collection: decode(BookCollection.self).map { collectionTable.merge($0) }
        case .activity: decode(Activity.self).map { activityTable.merge($0) }
        case .library:
            // A phone that has just joined still carries the default name, however recent it is.
            if let remote = decode(LibraryInfo.self),
                remote.updatedAt >= info.updatedAt || info.name == LibraryInfo.defaultName
            {
                info = remote
            }
        case .photo: break
        }
    }
}
