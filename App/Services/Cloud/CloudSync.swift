import CloudKit
import Observation
import os

/// Keeps the library equal on both phones, through the iCloud of whoever created it.
@MainActor @Observable
final class CloudSync: LibrarySyncing, Sendable {
    enum Status: Equatable {
        /// Off by choice, as in tests and sample data.
        case disabled
        /// This phone is not signed in to iCloud.
        case signedOut
        case syncing
        case upToDate
        case waiting(String)
    }

    struct Partner: Equatable {
        var name: String
        var hasAccepted: Bool
    }

    static let containerID = "iCloud.com.dodopok.Folium"

    var status = Status.disabled
    var partner: Partner?
    var share: CKShare?
    /// Set while the sync is stopped until the user decides what to do with the library.
    private(set) var pendingDecision: CloudPause?

    var isGuest: Bool {
        if case .guest = states.state.role { true } else { false }
    }

    @ObservationIgnored let library: LibraryStore
    @ObservationIgnored let states: CloudStateStore
    @ObservationIgnored private(set) var engine: CKSyncEngine?
    @ObservationIgnored let logger = Logger(subsystem: "com.dodopok.Folium", category: "cloud")
    @ObservationIgnored private let isEnabled: Bool
    /// Created on first use, because it needs the iCloud entitlement.
    @ObservationIgnored lazy var container = CKContainer(identifier: Self.containerID)

    init(library: LibraryStore, states: CloudStateStore = CloudStateStore(), isEnabled: Bool = true) {
        self.library = library
        self.states = states
        self.isEnabled = isEnabled
        library.sync = self
    }

    var database: CKDatabase { isGuest ? container.sharedCloudDatabase : container.privateCloudDatabase }
    var mapper: CloudRecordMapper { CloudRecordMapper(zoneID: (states.state.role ?? .owner).zoneID) }

    // MARK: - Life cycle

    /// Starts syncing the library that is open. Safe to call again whenever the app comes to the front.
    func start() async {
        guard isEnabled, library.isOpen, engine == nil else { return }
        guard await isSignedIn() else {
            status = .signedOut
            pendingDecision = nil
            return
        }
        let accountID = await currentAccountID()
        // Another call may have started the engine during the waits above.
        guard engine == nil else { return }
        switch states.state.start(as: accountID) {
        case .firstTime:
            states.update { $0.role = .owner }
            startEngine(accountID: accountID)
            uploadEverything()
        case .resume:
            startEngine(accountID: accountID)
            retryRefusedRecords()
        case .reconnect:
            startEngine(accountID: accountID)
            uploadEverything()
        case .blocked(let reason):
            pause(for: reason)
            return
        case .unknownAccount:
            status = .waiting("Sem resposta do iCloud")
            return
        }
        await refreshShare()
    }

    /// Stops syncing and keeps the library on this phone.
    func pause(for reason: CloudPause) {
        engine = nil
        states.update { $0.pause(for: reason) }
        partner = nil
        share = nil
        pendingDecision = reason.needsDecision ? reason : nil
        status =
            switch reason {
            case .signedOut: .signedOut
            case .accountChanged: .waiting("A conta do iCloud mudou")
            case .invitationEnded: .waiting("O convite foi encerrado")
            }
    }

    /// The user chose to keep the library of this phone in the account that is signed in now.
    func keepLibraryInCurrentAccount() async {
        guard pendingDecision != nil else { return }
        stopEngine(forgetting: true)
        await start()
    }

    private func currentAccountID() async -> String? {
        try? await container.userRecordID().recordName
    }

    func isSignedIn() async -> Bool {
        guard isEnabled else { return false }
        return (try? await container.accountStatus()) == .available
    }

    /// `accountID` is `nil` when iCloud did not answer; the one already known stays.
    func startEngine(accountID: String?) {
        states.update {
            $0.accountID = accountID ?? $0.accountID
            $0.pause = nil
        }
        pendingDecision = nil
        let configuration = CKSyncEngine.Configuration(
            database: database, stateSerialization: states.state.engine, delegate: self)
        engine = CKSyncEngine(configuration)
        status = .syncing
    }

    func stopEngine(forgetting forgetsState: Bool) {
        engine = nil
        if forgetsState { states.update { $0 = CloudState() } }
    }

    func uploadEverything() {
        // The zone of a guest belongs to whoever sent the invitation.
        if !isGuest { engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: mapper.zoneID))]) }
        enqueueSaves(library.allRecordIDs)
    }

    /// Library that already exists in this person's iCloud, from another phone or a previous installation.
    func existingRole() async -> LibraryRole? {
        guard await isSignedIn() else { return nil }
        if let shared = try? await container.sharedCloudDatabase.allRecordZones().first {
            return LibraryRole(joining: shared.zoneID)
        }
        let owned = try? await container.privateCloudDatabase.recordZone(for: LibraryRole.owner.zoneID)
        return owned == nil ? nil : .owner
    }

    /// Opens an empty library here and downloads the one that is in iCloud.
    func open(_ role: LibraryRole) async {
        let accountID = await currentAccountID()
        stopEngine(forgetting: true)
        library.openEmptyLibrary()
        states.update { $0.role = role }
        startEngine(accountID: accountID)
        do {
            try await engine?.fetchChanges()
        } catch {
            report(error)
        }
        await refreshShare()
    }

    func syncNow() async {
        guard let engine else { return await start() }
        retryRefusedRecords()
        do {
            try await engine.fetchChanges()
            try await engine.sendChanges()
        } catch {
            report(error)
        }
    }

    private func retryRefusedRecords() {
        guard states.state.refusedIDs?.isEmpty == false else { return }
        var refused: [String] = []
        states.update { refused = $0.takeRefused() }
        enqueueSaves(refused)
    }

    // MARK: - LibrarySyncing

    func enqueueSaves(_ recordIDs: [String]) {
        engine?.state.add(pendingRecordZoneChanges: recordIDs.map { .saveRecord(mapper.recordID(for: $0)) })
    }

    func enqueueDeletions(_ recordIDs: [String]) {
        engine?.state.add(pendingRecordZoneChanges: recordIDs.map { .deleteRecord(mapper.recordID(for: $0)) })
    }

    func report(_ error: Error) {
        logger.error("\(error.localizedDescription, privacy: .public)")
        status = .waiting(CloudErrorMessage.text(for: error))
    }
}

/// What the household screen says when iCloud does not answer.
enum CloudErrorMessage {
    static func text(for error: Error) -> String {
        switch (error as? CKError)?.code {
        case .networkFailure, .networkUnavailable: "Sem internet"
        case .notAuthenticated: "iCloud desligado neste iPhone"
        case .quotaExceeded: "Sem espaço no iCloud"
        default: "Nova tentativa em breve"
        }
    }
}
