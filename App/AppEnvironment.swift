import Foundation

/// Builds the objects shared by every screen.
@MainActor
struct AppEnvironment {
    let library: LibraryStore
    let cloud: CloudSync
    let router: AppRouter
    let identifier: BookIdentifier

    init() {
        library = LibraryStore()
        cloud = CloudSync(library: library, isEnabled: Self.usesCloud)
        router = AppRouter()
        identifier = BookIdentifier(library: library, recognizer: Self.recognizer, metadata: OnlineBookMetadata())
    }

    /// Claude when the server is set up, always with the on-device reading as a safety net.
    private static var recognizer: any Recognizer {
        guard let configuration = ServerRecognizer.Configuration.bundled else { return OnDeviceRecognizer() }
        return FallbackRecognizer(
            primary: ServerRecognizer(configuration: configuration), fallback: OnDeviceRecognizer())
    }

    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    private static var usesCloud: Bool {
        !isRunningTests && ProcessInfo.processInfo.environment["FOLIUM_TEMPORARY_LIBRARY"] == nil
    }
}
