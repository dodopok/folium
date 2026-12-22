import Foundation
import Synchronization
import Testing

@testable import Folium

struct ServerRecognizerTests {
    private func recognizer(
        _ host: String, status: Int = 200, body: String,
        inspect: @escaping @Sendable (URLRequest, Data) -> Void = { _, _ in }
    ) throws -> ServerRecognizer {
        let configuration = try #require(
            ServerRecognizer.Configuration(info: ["FoliumServerHost": host, "FoliumAppToken": "token"]))
        let session = StubURLProtocol.session(host: host) { request, data in
            inspect(request, data)
            return (status, body)
        }
        return ServerRecognizer(configuration: configuration, session: session)
    }

    @Test func `is off without a host or a token`() {
        #expect(ServerRecognizer.Configuration(info: [:]) == nil)
        #expect(ServerRecognizer.Configuration(info: ["FoliumServerHost": "x.app", "FoliumAppToken": " "]) == nil)
        let configuration = ServerRecognizer.Configuration(info: ["FoliumServerHost": "x.app", "FoliumAppToken": "t"])
        #expect(configuration?.baseURL.absoluteString == "https://x.app")
    }

    @Test func `sends the photo with the token and reads a book`() async throws {
        let recognizer = try recognizer(
            "book.test",
            body: """
                {"found":true,"title":" O Jardim das Marés ","subtitle":"","author":"Lia Prado","publisher":"",
                "year":"1998","isbn":"978-85-01-00000-0","confidence":"high"}
                """
        ) { request, data in
            #expect(request.url?.path() == "/v1/identify")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token")
            let body = try? JSONDecoder().decode([String: String].self, from: data)
            #expect(body?["kind"] == "book")
            #expect(Data(base64Encoded: body?["image"] ?? "")?.starts(with: [0xFF, 0xD8]) == true)
        }
        let book = try await recognizer.book(in: TestSupport.image())
        #expect(book?.title == "O Jardim das Marés")
        #expect(book?.confidence == .high)
        #expect(book?.isbn == "", "an ISBN with a wrong check digit must not be used")
    }

    @Test func `nothing found is not an error`() async throws {
        let recognizer = try recognizer(
            "none.test",
            body: """
                {"found":false,"title":"","subtitle":"","author":"","publisher":"","year":"","isbn":"","confidence":"low"}
                """)
        #expect(try await recognizer.book(in: TestSupport.image()) == nil)
    }

    @Test func `reads the spines of a shelf and drops impossible boxes`() async throws {
        let recognizer = try recognizer(
            "shelf.test",
            body: """
                {"spines":[
                {"box":[0.1,0.2,0.15,0.9],"title":"A","author":"","publisher":"","isLyingFlat":false,"readsUpwards":false,
                "isLegible":true},
                {"box":[0.3,0.2,0.3,0.9],"title":"B","author":"","publisher":"","isLyingFlat":false,"readsUpwards":true,
                "isLegible":true}]}
                """)
        let spines = try await recognizer.spines(in: TestSupport.image())
        #expect(spines.map(\.title) == ["A"])
        #expect(spines.first?.direction == .topToBottom)
        #expect(spines.first?.corners == nil, "a server from before the corners still works")
    }

    @Test func `reads the outline of a spine and whether it is covered`() async throws {
        let recognizer = try recognizer(
            "corners.test",
            body: """
                {"spines":[{"box":[0.1,0.2,0.2,0.9],"corners":[[0.1,0.2],[0.15,0.2],[0.2,0.9],[0.15,0.9]],"title":"A",
                "author":"","publisher":"","isLyingFlat":false,"readsUpwards":false,"isLegible":true,
                "isCovered":true}]}
                """)
        let spine = try #require(try await recognizer.spines(in: TestSupport.image()).first)
        #expect(spine.corners?.bottomRight == CGPoint(x: 0.2, y: 0.9))
        #expect(spine.isCovered)
    }

    @Test func `reads a comic whose number is missing`() async throws {
        let recognizer = try recognizer(
            "comic.test",
            body: """
                {"found":true,"series":"Mônica Jovem","number":null,"alternatives":[12,72],"confidence":"low",
                "isMonicaJovem":true}
                """)
        let comic = try await recognizer.comic(in: TestSupport.image())
        #expect(comic?.series == MonicaJovem.series)
        #expect(comic?.number == nil)
        #expect(comic?.alternatives == [12, 72])
    }

    @Test func `sends the photo again when the connection drops`() async throws {
        let configuration = try #require(
            ServerRecognizer.Configuration(info: ["FoliumServerHost": "drops.test", "FoliumAppToken": "token"]))
        let sent = Mutex<[Data]>([])
        let session = StubURLProtocol.session(host: "drops.test") { _, data in
            let count = sent.withLock { sent in
                sent.append(data)
                return sent.count
            }
            return count < 3 ? (StubURLProtocol.connectionLost, "") : (200, #"{"spines":[]}"#)
        }
        let recognizer = ServerRecognizer(configuration: configuration, session: session)
        #expect(try await recognizer.spines(in: TestSupport.image()).isEmpty)
        let bodies = sent.withLock { $0 }
        #expect(bodies.count == 3)
        #expect(Set(bodies).count == 1, "the server only knows it is the same photo if nothing changes")
    }

    @Test func `a cancelled reading does not start over on the phone`() async throws {
        let recognizer = FallbackRecognizer(
            primary: StubRecognizer(error: URLError(.cancelled)),
            fallback: StubRecognizer(book: RecognizedBook(title: "Do aparelho")))
        let reading = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await recognizer.book(in: TestSupport.image())
        }
        await #expect(throws: CancellationError.self) { try await reading.value }
    }

    @Test func `falls back to the phone when the server fails`() async throws {
        let server = try recognizer("down.test", status: 503, body: #"{"error":"server_not_configured"}"#)
        await #expect(throws: ServerRecognizer.Failure.badResponse(status: 503)) {
            try await server.book(in: TestSupport.image())
        }
        let recognizer = FallbackRecognizer(
            primary: server, fallback: StubRecognizer(book: RecognizedBook(title: "Do aparelho")))
        #expect(try await recognizer.book(in: TestSupport.image())?.title == "Do aparelho")
    }
}
