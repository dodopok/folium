import SwiftUI
import SwiftData
import TipKit

@main
struct FoliumApp: App {
    @State private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .preferredColorScheme(.dark)
                .tint(Theme.amber)
                .task { try? Tips.configure() }
        }
        .modelContainer(Store.container)
    }
}

/// Um único contêiner para o app e para os atalhos da Siri.
enum Store {
    static let container: ModelContainer = {
        let schema = Schema([Book.self, ComicSeries.self, ComicIssue.self, Household.self, Activity.self])
        do {
            return try ModelContainer(for: schema)
        } catch {
            fatalError("Não foi possível abrir a biblioteca: \(error)")
        }
    }()
}
