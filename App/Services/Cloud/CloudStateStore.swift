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

/// Why the sync stopped by itself.
enum CloudPause: String, Codable {
    /// This phone left iCloud. It continues when the same account comes back.
    case signedOut
    /// Another account is signed in now.
    case accountChanged
    /// Whoever created the library withdrew the invitation.
    case invitationEnded

    /// The library only goes to the account that is signed in now if the user asks for it.
    var needsDecision: Bool { self != .signedOut }
}

/// What must survive between launches so the sync continues from where it stopped.
struct CloudState: Codable {
    var role: LibraryRole?
    /// iCloud account that this library is synced with.
    var accountID: String?
    var pause: CloudPause?
    var engine: CKSyncEngine.State.Serialization?
    /// CloudKit's own fields of each record, needed to save over the version that is on the server.
    var systemFields: [String: Data] = [:]
    /// Records that iCloud refused. The engine forgets them, so they are sent again the next time the app opens.
    var refusedIDs: Set<String>? = []

    enum Start: Equatable {
        /// The library has never been in iCloud.
        case firstTime
        /// Continues from where it stopped.
        case resume
        /// The same account is back: what changed here in the meantime still has to be sent.
        case reconnect
        case blocked(CloudPause)
        /// iCloud did not say which account this is, so it is too early to send anything.
        case unknownAccount
    }

    /// What to do when the app opens with this account signed in.
    func start(as currentAccountID: String?) -> Start {
        guard role != nil else { return .firstTime }
        if pause == .invitationEnded { return .blocked(.invitationEnded) }
        guard let currentAccountID else { return pause == nil ? .resume : .unknownAccount }
        if let accountID, accountID != currentAccountID { return .blocked(.accountChanged) }
        guard pause != nil else { return .resume }
        return accountID == nil ? .blocked(.accountChanged) : .reconnect
    }

    /// Stops without forgetting whose library this is. The engine starts over when it comes back.
    mutating func pause(for reason: CloudPause) {
        pause = reason
        engine = nil
    }

    /// Notes the result of a save. Every record is either on the server or waiting for another try.
    mutating func saved(_ id: String, systemFields fields: Data) {
        systemFields[id] = fields
        refusedIDs?.remove(id)
    }

    mutating func refused(_ id: String) { refusedIDs = (refusedIDs ?? []).union([id]) }

    /// Takes the records that deserve another try.
    mutating func takeRefused() -> [String] {
        defer { refusedIDs = [] }
        return (refusedIDs ?? []).sorted()
    }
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
