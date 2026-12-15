import Foundation
import SwiftData

enum ActivityKind: String, CaseIterable {
    case place, spine, cover, story, check, comic, importLibib, isbn, tidy

    var leaves: Int {
        switch self {
        case .place: return 5
        case .spine: return 10
        case .cover: return 5
        case .story: return 20
        case .check: return 15
        case .comic: return 5
        case .importLibib: return 50
        case .isbn: return 5
        case .tidy: return 15
        }
    }

    var symbol: String {
        switch self {
        case .place: return "books.vertical.fill"
        case .spine: return "camera.fill"
        case .cover: return "photo.fill"
        case .story: return "text.book.closed.fill"
        case .check: return "checkmark.seal.fill"
        case .comic: return "book.pages.fill"
        case .importLibib: return "shippingbox.fill"
        case .isbn: return "barcode.viewfinder"
        case .tidy: return "wand.and.stars"
        }
    }
}

struct Mission: Identifiable {
    var id: String
    var title: String
    var kind: ActivityKind
    var target: Int
    var reward: Int

    static let weekly: [Mission] = [
        Mission(id: "spines", title: "Fotografar 10 lombadas", kind: .spine, target: 10, reward: 40),
        Mission(id: "check", title: "Conferir uma prateleira", kind: .check, target: 1, reward: 25),
        Mission(id: "story", title: "Contar a história de uma raridade", kind: .story, target: 1, reward: 30),
        Mission(id: "place", title: "Dar lugar a 15 livros", kind: .place, target: 15, reward: 30),
    ]

    static func weekKey(_ date: Date = Date(), calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(parts.yearForWeekOfYear ?? 0)-S\(parts.weekOfYear ?? 0)"
    }

    static func weekStart(_ date: Date = Date(), calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
    }

    func progress(in activities: [Activity], now: Date = Date()) -> Int {
        let start = Mission.weekStart(now)
        return activities.filter { $0.kindRaw == kind.rawValue && $0.date >= start }.count
    }
}

struct Decor: Identifiable, Hashable {
    var id: String
    var emoji: String
    var name: String
    var level: Int

    static let all: [Decor] = [
        Decor(id: "caneca", emoji: "☕️", name: "Caneca de café", level: 1),
        Decor(id: "vela", emoji: "🕯️", name: "Vela", level: 1),
        Decor(id: "samambaia", emoji: "🪴", name: "Samambaia", level: 2),
        Decor(id: "ampulheta", emoji: "⏳", name: "Ampulheta", level: 3),
        Decor(id: "lanterna", emoji: "🏮", name: "Lanterna", level: 3),
        Decor(id: "gato", emoji: "🐈", name: "Gato dorminhoco", level: 4),
        Decor(id: "globo", emoji: "🌍", name: "Globo", level: 5),
        Decor(id: "radio", emoji: "📻", name: "Rádio antigo", level: 6),
    ]

    static func find(_ id: String?) -> Decor? {
        guard let id else { return nil }
        return all.first { $0.id == id }
    }
}

struct Stamp: Identifiable {
    var id: String
    var title: String
    var detail: String
    var symbol: String
    var earned: Bool

    static func all(books: [Book], issues: [ComicIssue], activities: [Activity]) -> [Stamp] {
        let placed = books.filter(\.isPlaced).count
        let spines = books.filter { $0.spineImage != nil }.count
        let stories = books.filter { $0.isRare && !$0.rarityWhy.isEmpty }.count
        let checks = activities.filter { $0.kindRaw == ActivityKind.check.rawValue }.count
        return [
            Stamp(id: "move", title: "Mudança feita", detail: "Trazer o acervo do Libib", symbol: "shippingbox.fill", earned: books.count >= 50),
            Stamp(id: "first", title: "Primeiro lugar", detail: "Colocar um livro na estante", symbol: "books.vertical.fill", earned: placed >= 1),
            Stamp(id: "shelf50", title: "Meia centena", detail: "50 livros com endereço", symbol: "square.stack.3d.up.fill", earned: placed >= 50),
            Stamp(id: "all", title: "Casa em ordem", detail: "Nenhum livro na caixa", symbol: "house.fill", earned: !books.isEmpty && placed == books.count),
            Stamp(id: "spine10", title: "Olho de lombada", detail: "10 lombadas fotografadas", symbol: "camera.fill", earned: spines >= 10),
            Stamp(id: "spine100", title: "Estante viva", detail: "100 lombadas fotografadas", symbol: "camera.aperture", earned: spines >= 100),
            Stamp(id: "story", title: "Contador de histórias", detail: "Explicar uma raridade", symbol: "text.book.closed.fill", earned: stories >= 1),
            Stamp(id: "story5", title: "Curadoria", detail: "5 raridades com história", symbol: "crown.fill", earned: stories >= 5),
            Stamp(id: "check", title: "Tudo no lugar", detail: "Conferir 3 prateleiras", symbol: "checkmark.seal.fill", earned: checks >= 3),
            Stamp(id: "comic25", title: "Álbum andando", detail: "25 gibis no álbum", symbol: "book.pages.fill", earned: issues.count >= 25),
            Stamp(id: "comic100", title: "Álbum cheio", detail: "100 gibis no álbum", symbol: "star.fill", earned: issues.count >= 100),
        ]
    }
}

enum Game {
    /// Registra o que foi feito, dá as folhas e confere as missões da semana.
    @MainActor
    static func award(_ kind: ActivityKind, _ text: String, times: Int = 1, ctx: ModelContext, app: AppState?) {
        let house = Household.current(ctx)
        let count = max(1, times)
        var earned = 0
        for _ in 0..<count {
            ctx.insert(Activity(kind: kind, text: text, leaves: kind.leaves))
            earned += kind.leaves
        }

        var message = text
        let activities = (try? ctx.fetch(FetchDescriptor<Activity>())) ?? []
        let week = Mission.weekKey()
        var claimed = Set(house.claimedRaw.split(separator: ",").map(String.init))
        for mission in Mission.weekly where mission.kind == kind {
            let key = "\(week):\(mission.id)"
            if !claimed.contains(key) && mission.progress(in: activities) >= mission.target {
                claimed.insert(key)
                earned += mission.reward
                message = "Missão cumprida: \(mission.title)"
            }
        }
        // Guarda só as semanas recentes para o texto não crescer para sempre.
        house.claimedRaw = claimed.filter { $0.hasPrefix(week) }.sorted().joined(separator: ",")

        let before = house.level
        house.leaves += earned
        if house.level > before {
            message = "Nível \(house.level): \(house.levelName)"
        }
        app?.celebrate(message, leaves: earned)
    }
}
