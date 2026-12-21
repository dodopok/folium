import CloudKit

extension CloudSync {
    enum SharingFailure: LocalizedError {
        case signedOut

        var errorDescription: String? { "Entre no iCloud nos Ajustes deste iPhone para enviar o convite." }
    }

    /// The share of the whole library, created the first time someone is invited.
    func shareForInvitation() async throws -> CKShare {
        if engine == nil { await start() }
        guard let engine else { throw SharingFailure.signedOut }
        if share == nil { await refreshShare() }
        if let share { return share }

        // The zone must exist before it can be shared.
        try await engine.sendChanges()
        let newShare = CKShare(recordZoneID: mapper.zoneID)
        newShare[CKShare.SystemFieldKey.title] = library.info.name
        newShare.publicPermission = .none
        let result = try await database.modifyRecords(saving: [newShare], deleting: [])
        let saved = try result.saveResults[newShare.recordID]?.get() as? CKShare ?? newShare
        updatePartner(from: saved)
        return saved
    }

    /// Opened from the invitation link.
    func accept(_ metadata: CKShare.Metadata) async {
        do {
            _ = try await container.accept(metadata)
            guard metadata.participantRole != .owner else { return }
            library.saveNow()
            await open(LibraryRole(joining: metadata.share.recordID.zoneID))
        } catch {
            report(error)
        }
    }

    func refreshShare() async {
        guard states.state.role != nil else { return }
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: mapper.zoneID)
        if let share = try? await database.record(for: shareID) as? CKShare { updatePartner(from: share) }
    }

    func updatePartner(from share: CKShare) {
        self.share = share
        let other = isGuest ? share.owner : share.participants.first { $0.role != .owner }
        partner = other.map { participant in
            let name = participant.userIdentity.nameComponents.map { $0.formatted(.name(style: .short)) }
            return Partner(name: name ?? "", hasAccepted: participant.acceptanceStatus == .accepted)
        }
    }

    func sharingStopped() {
        share = nil
        partner = nil
    }
}
