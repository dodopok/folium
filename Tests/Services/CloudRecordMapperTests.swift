import CloudKit
import Testing

@testable import Folium

struct CloudRecordMapperTests {
    private let mapper = CloudRecordMapper(zoneID: CKRecordZone.ID(zoneName: "Library", ownerName: "owner"))

    @Test func `a record goes to iCloud and comes back`() throws {
        let payload = Data(#"{"title":"A"}"#.utf8)
        let record = try #require(mapper.record(id: "book.1", systemFields: nil, payload: payload, photo: nil))
        #expect(record.recordID.zoneID == mapper.zoneID)
        let change = try #require(CloudRecordMapper.change(from: record))
        #expect(change.kind == .book)
        #expect(change.payload == payload)
    }

    @Test func `reuses the version seen on the server`() throws {
        let first = try #require(mapper.record(id: "book.1", systemFields: nil, payload: Data(), photo: nil))
        let again = mapper.record(id: "book.1", systemFields: first.systemFields, payload: Data([1]), photo: nil)
        #expect(again?.recordID == first.recordID)
        // Fields saved for another record are ignored.
        let other = mapper.record(id: "book.2", systemFields: first.systemFields, payload: Data([1]), photo: nil)
        #expect(other?.recordID.recordName == "book.2")
    }

    @Test func `unknown ids and empty records are not sent`() {
        #expect(mapper.record(id: "whatever", systemFields: nil, payload: Data(), photo: nil) == nil)
        #expect(mapper.record(id: "book.1", systemFields: nil, payload: nil, photo: nil) == nil)
    }

    @Test func `photos carry their file`() throws {
        let file = TestSupport.temporaryDirectory().appendingPathComponent("a.jpg")
        try Data([1, 2, 3]).write(to: file)
        let record = try #require(mapper.record(id: "photo.abc", systemFields: nil, payload: nil, photo: file))
        #expect(CloudRecordMapper.photo(from: record)?.id == "abc")
        #expect(CloudRecordMapper.photoID(recordName: "book.1") == nil)
    }
}
