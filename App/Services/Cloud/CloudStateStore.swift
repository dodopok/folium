import CloudKit
import Foundation

/// Which side of the shared library this phone is on.
enum LibraryRole: Codable, Equatable {
    /// The library lives in this person's iCloud.
    case owner
    /// The library lives in the iCloud of whoever sent the invitation.
    case guest(zoneName: String, zoneOwner: String)

    static let ownedZoneName = "Library"

    var zoneID: CKRecordZone.ID {
        switch self {
        case .owner: CKRecordZone.ID(zoneName: Self.ownedZoneName)
        case .guest(let zoneName, let zoneOwner): CKRecordZone.ID(zoneName: zoneName, ownerName: zoneOwner)
        }
    }

    init(joining zoneID: CKRecordZone.ID) { self = .guest(zoneName: zoneID.zoneName, zoneOwner: zoneID.ownerName) }
}

/// What must survive between launches so the sync continues from where it stopped.
struct CloudState: Codable {
    var role: LibraryRole?
    var engine: CKSyncEngine.State.Serialization?
    /// CloudKit's own fields of each record, needed to save over the version that is on the server.
    var systemFields: [String: Data] = [:]
}

final class CloudStateStore {
    private let file: URL
    private(set) var state: CloudState

    init(directory: URL = AppDirectories.library) {
        file = directory.appendingPathComponent("cloud.json")
        state =
            (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(CloudState.self, from: $0) }
            ?? CloudState()
    }

    func update(_ change: (inout CloudState) -> Void) {
        change(&state)
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: file, options: .atomic)
    }
}
