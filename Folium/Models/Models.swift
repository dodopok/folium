import Foundation
import SwiftData
import SwiftUI

enum DisplayStyle: String, CaseIterable, Identifiable {
    case photo, cover, text
    var id: String { rawValue }
    var label: String {
        switch self {
        case .photo: return "Lombada"
        case .cover: return "Capa"
        case .text: return "Texto"
        }
    }
}

enum Reader: String, CaseIterable, Identifiable {
    case none, me, partner, both
    var id: String { rawValue }
}

// Todos os campos têm valor padrão e não há restrição de unicidade,
// para o modelo continuar compatível com o CloudKit quando a partilha chegar.

@Model
final class Book {
    var uid: UUID = UUID()
    var title: String = ""
    var author: String = ""
    var publisher: String = ""
    var year: String = ""
    var isbn: String = ""
    var summary: String = ""
    var notes: String = ""
    var tagsRaw: String = ""
    var pages: Int = 0
    var isComic: Bool = false
    var addedAt: Date = Date()

    /// -1 é a caixa do Libib, 0 em diante são as estantes A, B, C…
    var module: Int = -1
    /// 0 é o topo, 1 em diante são as prateleiras de cima para baixo.
    var shelf: Int = 0
    var position: Int = 0
    var lying: Bool = false
    var lastSeenAt: Date?

    @Attribute(.externalStorage) var spineImage: Data?
    @Attribute(.externalStorage) var coverImage: Data?
    var displayRaw: String = DisplayStyle.text.rawValue
    var scale: Double = 1.0

    var readerRaw: String = Reader.none.rawValue

    var isRare: Bool = false
    var rarityEdition: String = ""
    var rarityWhy: String = ""

    init(title: String = "", author: String = "") {
        self.title = title
        self.author = author
    }
}

extension Book {
    var display: DisplayStyle {
        get { DisplayStyle(rawValue: displayRaw) ?? .text }
        set { displayRaw = newValue.rawValue }
    }

    var reader: Reader {
        get { Reader(rawValue: readerRaw) ?? .none }
        set { readerRaw = newValue.rawValue }
    }

    var isPlaced: Bool { module >= 0 }

    var tags: [String] {
        tagsRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var seed: UInt64 { StableHash.of(title + "|" + author) }

    var spineColor: Color {
        Theme.spinePalette[Int(seed % UInt64(Theme.spinePalette.count))]
    }

    /// Pequena variação de altura para a fileira não ficar reta demais.
    var heightJitter: Double { 0.86 + Double((seed >> 8) % 100) / 100 * 0.14 }

    var spineWidth: Double {
        if pages > 0 { return min(46, max(18, 14 + Double(pages) / 22)) }
        return 22 + Double((seed >> 16) % 14)
    }

    var addressText: String {
        guard isPlaced else { return "Na caixa do Libib" }
        return "Estante \(Shelving.letter(module)) · \(Shelving.shelfName(shelf))"
    }

    /// Texto usado na busca.
    var haystack: String {
        TextTools.fold([title, author, publisher, isbn, tagsRaw].joined(separator: " "))
    }
}

@Model
final class ComicSeries {
    var uid: UUID = UUID()
    var name: String = ""
    var total: Int = 100
    var createdAt: Date = Date()

    init(name: String = "", total: Int = 100) {
        self.name = name
        self.total = total
    }
}

/// Só existe registro para as edições que a casa tem.
@Model
final class ComicIssue {
    var uid: UUID = UUID()
    var seriesID: UUID = UUID()
    var number: Int = 0
    var acquiredAt: Date = Date()
    @Attribute(.externalStorage) var coverImage: Data?

    init(seriesID: UUID = UUID(), number: Int = 0) {
        self.seriesID = seriesID
        self.number = number
    }
}

@Model
final class Household {
    var name: String = "Nossa biblioteca"
    var me: String = ""
    var partner: String = ""
    var leaves: Int = 0
    var moduleCount: Int = 4
    var shelfCount: Int = 5
    /// JSON de "estante-prateleira" para o enfeite escolhido.
    var decorRaw: String = "{}"
    /// Missões já premiadas, separadas por vírgula.
    var claimedRaw: String = ""
    var createdAt: Date = Date()

    init() {}
}

extension Household {
    var decor: [String: String] {
        get {
            guard let data = decorRaw.data(using: .utf8),
                  let dict = try? JSONDecoder().decode([String: String].self, from: data)
            else { return [:] }
            return dict
        }
        set {
            if let data = try? JSONEncoder().encode(newValue), let text = String(data: data, encoding: .utf8) {
                decorRaw = text
            }
        }
    }

    var level: Int { leaves / 100 + 1 }
    var levelProgress: Double { Double(leaves % 100) / 100 }

    var levelName: String {
        let names = [
            "Leitores de sofá", "Arrumadores de estante", "Guardiões do acervo",
            "Bibliotecários da casa", "Curadores de raridades", "Mestres do Folium",
        ]
        return names[min(level - 1, names.count - 1)]
    }

    var meName: String { me.isEmpty ? "Eu" : me }
    var partnerName: String { partner.isEmpty ? "Meu par" : partner }

    func readerLabel(_ reader: Reader) -> String {
        switch reader {
        case .none: return "Ninguém"
        case .me: return meName
        case .partner: return partnerName
        case .both: return "Nós dois"
        }
    }

    static func current(_ ctx: ModelContext) -> Household {
        if let found = try? ctx.fetch(FetchDescriptor<Household>()).first { return found }
        let house = Household()
        ctx.insert(house)
        return house
    }
}

@Model
final class Activity {
    var date: Date = Date()
    var kindRaw: String = ""
    var text: String = ""
    var leaves: Int = 0

    init(kind: ActivityKind, text: String, leaves: Int) {
        self.kindRaw = kind.rawValue
        self.text = text
        self.leaves = leaves
    }
}

extension Activity {
    var kind: ActivityKind { ActivityKind(rawValue: kindRaw) ?? .place }
}

/// Primeira abertura: cria a casa e o álbum que a família já coleciona.
enum Seed {
    static func ensure(_ ctx: ModelContext) {
        _ = Household.current(ctx)
        let series = (try? ctx.fetch(FetchDescriptor<ComicSeries>())) ?? []
        if series.isEmpty {
            ctx.insert(ComicSeries(name: "Turma da Mônica Jovem · 1ª série", total: 100))
        }
    }
}
