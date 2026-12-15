import AppIntents
import SwiftData

/// "Onde está o livro?" pela Siri, pelo Spotlight e pelos Atalhos.
struct FindBookIntent: AppIntent {
    static var title: LocalizedStringResource = "Onde está o livro?"
    static var description = IntentDescription("Diz em que estante e prateleira o livro mora.")

    @Parameter(title: "Título do livro")
    var query: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let ctx = Store.container.mainContext
        let books = (try? ctx.fetch(FetchDescriptor<Book>())) ?? []
        guard let hit = Matcher.best(for: query, in: books, limit: 1).first?.book else {
            return .result(dialog: "Não achei nenhum livro parecido com \(query) no acervo.")
        }
        if hit.isPlaced {
            let place = Shelving.ordinal(of: hit, among: books)
            return .result(dialog: "\(hit.title) está na \(hit.addressText), \(place)º a partir da esquerda.")
        }
        return .result(dialog: "\(hit.title) ainda está na caixa, sem lugar na estante.")
    }
}

struct FoliumShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: FindBookIntent(),
            phrases: ["Onde está o livro no \(.applicationName)", "Achar um livro no \(.applicationName)"],
            shortTitle: "Achar livro",
            systemImageName: "books.vertical.fill"
        )
    }
}
