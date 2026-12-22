import CloudKit
import Foundation
import Testing

@testable import Folium

struct CloudStateTests {
    @Test func `refused records are tried again once, even after the app closes`() {
        let directory = TestSupport.temporaryDirectory()
        CloudStateStore(directory: directory).update { state in
            state.refused("book.2")
            state.refused("book.1")
            state.refused("book.1")
        }
        let reopened = CloudStateStore(directory: directory)
        var retried: [String] = []
        reopened.update { retried = $0.takeRefused() }
        #expect(retried == ["book.1", "book.2"])
        reopened.update { retried = $0.takeRefused() }
        #expect(retried.isEmpty)
    }

    @Test func `a saved record no longer waits`() {
        var state = CloudState()
        state.refused("book.1")
        state.saved("book.1", systemFields: Data([1]))
        #expect(state.takeRefused().isEmpty)
        #expect(state.systemFields["book.1"] == Data([1]))
    }

    @Test func `reads a file from before refused records existed`() throws {
        let state = try JSONDecoder().decode(CloudState.self, from: Data(#"{"systemFields":{}}"#.utf8))
        #expect(state.refusedIDs == nil)
    }

    // MARK: - Which account

    @Test func `the first time, the library goes to the account that is signed in`() {
        #expect(CloudState().start(as: "ana") == .firstTime)
    }

    @Test func `a guest who leaves iCloud comes back as a guest`() {
        var state = Self.guest(account: "ana")
        state.systemFields["book.1"] = Data([1])
        state.pause(for: .signedOut)
        #expect(state.role == Self.guest(account: "ana").role)
        #expect(state.systemFields["book.1"] == Data([1]))
        #expect(state.start(as: "ana") == .reconnect)
    }

    @Test func `another account never receives the library without being asked`() {
        var state = Self.guest(account: "ana")
        #expect(state.start(as: "bia") == .blocked(.accountChanged))
        state.pause(for: .signedOut)
        #expect(state.start(as: "bia") == .blocked(.accountChanged))
        state.pause(for: .accountChanged)
        #expect(state.start(as: "bia") == .blocked(.accountChanged))
        #expect(state.start(as: "ana") == .reconnect)
    }

    @Test func `waits when iCloud does not say who is signed in`() {
        var state = Self.guest(account: "ana")
        #expect(state.start(as: nil) == .resume)
        state.pause(for: .signedOut)
        #expect(state.start(as: nil) == .unknownAccount)
    }

    @Test func `a withdrawn invitation stays stopped until the user decides`() {
        var state = Self.guest(account: "ana")
        state.pause(for: .invitationEnded)
        #expect(state.start(as: "ana") == .blocked(.invitationEnded))
    }

    @Test func `versions from before the account was noted keep syncing`() {
        #expect(CloudState(role: .owner).start(as: "ana") == .resume)
    }

    private static func guest(account: String) -> CloudState {
        CloudState(role: .guest(zoneName: "Library", zoneOwner: "bia"), accountID: account)
    }
}

@MainActor
struct InvitationTests {
    private let zone = CKRecordZone.ID(zoneName: "Library", ownerName: "bia")

    private func cloud(_ library: LibraryStore, _ state: CloudState = CloudState()) -> CloudSync {
        let states = CloudStateStore(directory: TestSupport.temporaryDirectory())
        states.update { $0 = state }
        return CloudSync(library: library, states: states, isEnabled: false)
    }

    @Test func `opens at once when there is no library yet`() {
        let library = LibraryStore(
            storage: MemoryStorage(), photos: PhotoStore(directory: TestSupport.temporaryDirectory()),
            profile: TestSupport.profile())
        #expect(cloud(library).effect(ofJoining: zone) == .opens)
    }

    @Test func `asks before taking the place of a library`() {
        #expect(cloud(TestSupport.store([.sample("1")])).effect(ofJoining: zone) == .replaces)
    }

    @Test func `the same invitation does nothing twice, but reopens a library that stopped`() {
        var state = CloudState(role: LibraryRole(joining: zone), accountID: "ana")
        let library = TestSupport.store([.sample("1")])
        #expect(cloud(library, state).effect(ofJoining: zone) == .nothing)
        state.pause(for: .invitationEnded)
        #expect(cloud(library, state).effect(ofJoining: zone) == .replaces)
    }
}
