import Foundation

/// Whether photos can be read by Claude right now. Without it they are read on the phone.
enum ServerStatus: Equatable {
    case ready, notConfigured, unreachable

    private struct Health: Decodable { var configured: Bool }

    static func check(
        _ configuration: ServerRecognizer.Configuration? = .bundled, session: URLSession = .shared
    ) async -> ServerStatus {
        guard let configuration else { return .notConfigured }
        var request = URLRequest(url: configuration.baseURL.appendingPathComponent("health"))
        request.timeoutInterval = 10
        guard
            let (data, _) = try? await session.data(for: request),
            let health = try? JSONDecoder().decode(Health.self, from: data)
        else { return .unreachable }
        return health.configured ? .ready : .notConfigured
    }
}
