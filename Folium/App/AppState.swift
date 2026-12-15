import SwiftUI
import Observation

enum AppTab: String, CaseIterable, Identifiable {
    case shelf, collections, comics, journey
    var id: String { rawValue }

    var title: String {
        switch self {
        case .shelf: return "Estante"
        case .collections: return "Coleções"
        case .comics: return "Gibis"
        case .journey: return "Jornada"
        }
    }

    var symbol: String {
        switch self {
        case .shelf: return "books.vertical.fill"
        case .collections: return "sparkles.rectangle.stack.fill"
        case .comics: return "book.pages.fill"
        case .journey: return "leaf.fill"
        }
    }
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var leaves: Int
}

@Observable
final class AppState {
    var tab: AppTab = .shelf
    /// Livro que deve acender na estante.
    var highlight: UUID?
    var toast: Toast?
    /// Cada incremento solta uma revoada de folhas.
    var burst = 0
    var showScan = false

    func celebrate(_ text: String, leaves: Int) {
        toast = Toast(text: text, leaves: leaves)
        if leaves > 0 { burst += 1 }
    }

    func light(_ book: Book) {
        guard book.isPlaced else { return }
        tab = .shelf
        highlight = book.uid
    }
}
