import Foundation
import Testing

@testable import Folium

struct ServerStatusTests {
    private func status(_ host: String, body: String) async throws -> ServerStatus {
        let configuration = try #require(
            ServerRecognizer.Configuration(info: ["FoliumServerHost": host, "FoliumAppToken": "token"]))
        return await ServerStatus.check(
            configuration, session: StubURLProtocol.session(host: host) { _, _ in (200, body) })
    }

    @Test func `tells whether the server has the key`() async throws {
        #expect(try await status("ready.test", body: #"{"ok":true,"configured":true}"#) == .ready)
        #expect(try await status("nokey.test", body: #"{"ok":true,"configured":false}"#) == .notConfigured)
        #expect(try await status("broken.test", body: "<html>") == .unreachable)
        #expect(await ServerStatus.check(nil) == .notConfigured)
    }
}
