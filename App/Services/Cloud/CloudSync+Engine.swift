import CloudKit

extension CloudSync: CKSyncEngineDelegate {
    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // An engine that was replaced may still deliver events.
        guard syncEngine === engine else { return }
        switch event {
        case .stateUpdate(let update):
            states.update { $0.engine = update.stateSerialization }
        case .accountChange(let change):
            accountChanged(change)
        case .fetchedDatabaseChanges(let changes):
            zonesDeleted(changes.deletions)
        case .fetchedRecordZoneChanges(let changes):
            received(changes)
        case .sentRecordZoneChanges(let changes):
            sent(changes)
        case .willFetchChanges, .willSendChanges:
            status = .syncing
        case .didFetchChanges, .didSendChanges:
            if status == .syncing { status = .upToDate }
        default:
            break
        }
    }

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { recordID in
            await self.recordToSend(recordID, engine: syncEngine)
        }
    }

    private func recordToSend(_ recordID: CKRecord.ID, engine: CKSyncEngine) -> CKRecord? {
        let id = recordID.recordName
        let photo = CloudRecordMapper.photoID(recordName: id).map(library.photos.url).flatMap {
            FileManager.default.fileExists(atPath: $0.path) ? $0 : nil
        }
        let record = mapper.record(
            id: id, systemFields: states.state.systemFields[id], payload: library.payload(for: id), photo: photo)
        // Deleted before it had a chance to be sent.
        if record == nil { engine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)]) }
        return record
    }

    // MARK: - Receiving

    private func received(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) {
        let records = changes.modifications.map(\.record)
        states.update { state in
            for record in records { state.systemFields[record.recordID.recordName] = record.systemFields }
            for deletion in changes.deletions { state.systemFields[deletion.recordID.recordName] = nil }
        }
        for case let share as CKShare in records { updatePartner(from: share) }
        library.importPhotos(records.compactMap(CloudRecordMapper.photo))

        let deletedIDs = changes.deletions.map(\.recordID.recordName)
        deletedIDs.compactMap(CloudRecordMapper.photoID).forEach(library.photos.delete)
        library.merge(records.compactMap(CloudRecordMapper.change), deletedIDs: deletedIDs)
    }

    // MARK: - Sending

    private func sent(_ changes: CKSyncEngine.Event.SentRecordZoneChanges) {
        states.update { state in
            for record in changes.savedRecords {
                state.saved(record.recordID.recordName, systemFields: record.systemFields)
            }
            for recordID in changes.deletedRecordIDs { state.systemFields[recordID.recordName] = nil }
        }
        changes.failedRecordSaves.forEach { recover($0.record.recordID, from: $0.error) }
    }

    private func recover(_ recordID: CKRecord.ID, from error: CKError) {
        let id = recordID.recordName
        switch error.code {
        case .serverRecordChanged:
            // Both phones changed the same record. The most recent change stays.
            guard let serverRecord = error.serverRecord else { return }
            states.update { $0.systemFields[id] = serverRecord.systemFields }
            guard let change = CloudRecordMapper.change(from: serverRecord) else { return }
            library.merge([change], deletedIDs: [])
            if library.payload(for: id) != change.payload { enqueueSaves([id]) }
        case .zoneNotFound where !isGuest:
            engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: recordID.zoneID))])
            states.update { $0.systemFields[id] = nil }
            enqueueSaves([id])
        case .unknownItem:
            states.update { $0.systemFields[id] = nil }
            enqueueSaves([id])
        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .notAuthenticated,
            .operationCancelled, .requestRateLimited:
            // The engine tries again by itself.
            break
        default:
            states.update { $0.refused(id) }
            report(error)
        }
    }

    // MARK: - Account and zones

    private func accountChanged(_ change: CKSyncEngine.Event.AccountChange) {
        switch change.changeType {
        case .signIn:
            if !isGuest { uploadEverything() }
        case .signOut:
            stopEngine(forgetting: true)
            partner = nil
            share = nil
            status = .signedOut
        case .switchAccounts:
            // The library stays on this phone, but is not sent to someone else's iCloud without being asked.
            stopEngine(forgetting: true)
            partner = nil
            share = nil
            status = .waiting("A conta do iCloud mudou")
        @unknown default:
            break
        }
    }

    private func zonesDeleted(_ deletions: [CKDatabase.DatabaseChange.Deletion]) {
        guard deletions.contains(where: { $0.zoneID == mapper.zoneID }) else { return }
        partner = nil
        share = nil
        if isGuest {
            // The invitation was withdrawn. What was already downloaded stays here.
            stopEngine(forgetting: true)
            status = .waiting("O convite foi encerrado")
        } else {
            states.update { $0.systemFields = [:] }
            uploadEverything()
        }
    }
}
