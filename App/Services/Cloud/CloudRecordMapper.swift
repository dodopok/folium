import CloudKit
import Foundation

/// Translates library records to CloudKit and back. Everything uses a single record type with a JSON payload,
/// so new fields in the app never need a change in the CloudKit schema.
struct CloudRecordMapper {
    static let recordType = "Item"

    private enum Field {
        static let kind = "kind"
        static let payload = "payload"
        static let photo = "photo"
    }

    let zoneID: CKRecordZone.ID

    func recordID(for id: String) -> CKRecord.ID { CKRecord.ID(recordName: id, zoneID: zoneID) }

    /// `systemFields` comes from the last version seen on the server, when there is one.
    func record(id: String, systemFields: Data?, payload: Data?, photo: URL?) -> CKRecord? {
        guard let kind = RecordKind(recordID: id), payload != nil || photo != nil else { return nil }
        let recordID = recordID(for: id)
        let known = systemFields.flatMap(CKRecord.init(systemFields:)).flatMap { $0.recordID == recordID ? $0 : nil }
        let record = known ?? CKRecord(recordType: Self.recordType, recordID: recordID)
        record[Field.kind] = kind.rawValue
        record[Field.payload] = payload
        record[Field.photo] = photo.map(CKAsset.init(fileURL:))
        return record
    }

    static func change(from record: CKRecord) -> LibraryStore.RemoteChange? {
        guard
            record.recordType == recordType, let kind = RecordKind(recordID: record.recordID.recordName),
            let payload = record[Field.payload] as? Data
        else { return nil }
        return LibraryStore.RemoteChange(kind: kind, payload: payload)
    }

    /// Photo id and the temporary file that CloudKit downloaded.
    static func photo(from record: CKRecord) -> (id: String, file: URL)? {
        guard
            record.recordType == recordType, let id = photoID(recordName: record.recordID.recordName),
            let file = (record[Field.photo] as? CKAsset)?.fileURL
        else { return nil }
        return (id, file)
    }

    /// "photo.<id>" → "<id>".
    static func photoID(recordName: String) -> String? {
        guard RecordKind(recordID: recordName) == .photo else { return nil }
        return String(recordName.dropFirst(RecordKind.photo.rawValue.count + 1))
    }
}

extension CKRecord {
    convenience init?(systemFields: Data) {
        guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: systemFields) else { return nil }
        unarchiver.requiresSecureCoding = true
        self.init(coder: unarchiver)
        unarchiver.finishDecoding()
    }

    var systemFields: Data {
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        encodeSystemFields(with: archiver)
        archiver.finishEncoding()
        return archiver.encodedData
    }
}
