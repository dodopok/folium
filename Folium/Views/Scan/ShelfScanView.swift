import SwiftUI
import SwiftData

struct ShelfItem: Identifiable {
    enum Choice: Hashable {
        case book(UUID)
        case new
        case skip
    }

    let id = UUID()
    var crop: UIImage
    var title: String
    var author: String
    var candidates: [BookMatch]
    var choice: Choice
}

/// Uma foto da prateleira inteira: o Claude lê as lombadas e o Folium recorta e guarda em ordem.
struct ShelfScanView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var app
    @Query private var books: [Book]
    @Query private var houses: [Household]

    @State private var image: UIImage?
    @State private var target: ShelfRef?
    @State private var items: [ShelfItem] = []
    @State private var busy = false
    @State private var note: String?
    @State private var pickingFor: UUID?

    private var kept: [ShelfItem] { items.filter { $0.choice != .skip } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !ClaudeClient.hasKey { keyCard }
                if let image {
                    photo(image)
                    if items.isEmpty { readControls(image) } else { review }
                } else {
                    intro
                }
                if let note {
                    Text(note).font(Theme.text(14)).foregroundStyle(Theme.clay)
                }
            }
            .padding(20)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: items.count)
        }
        .cozyScreen()
        .navigationTitle("Prateleira inteira")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: Binding(get: { pickingFor != nil }, set: { if !$0 { pickingFor = nil } })) {
            BookPickerView(title: "Qual livro é este?") { picked in
                if let index = items.firstIndex(where: { $0.id == pickingFor }) {
                    items[index].choice = .book(picked.uid)
                    if !items[index].candidates.contains(where: { $0.book.uid == picked.uid }) {
                        items[index].candidates.insert(BookMatch(book: picked, score: 1), at: 0)
                    }
                }
            }
        }
    }

    private var keyCard: some View {
        Label("Esta leitura usa a sua chave da Anthropic. Cadastre em Jornada, Ajustes.", systemImage: "key.fill")
            .font(Theme.text(14))
            .foregroundStyle(Theme.amber)
            .cozyCard()
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Fotografe uma prateleira").font(Theme.title(24))
            Text("De frente, com boa luz e as lombadas legíveis. Uma prateleira por foto funciona melhor do que a estante toda.")
                .font(Theme.text(15))
                .foregroundStyle(Theme.muted)
            ImageSourceButtons(cameraTitle: "Fotografar a prateleira") { picked in
                image = picked
                items = []
                note = nil
            }
        }
    }

    private func photo(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 220)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay {
                if busy {
                    ScanSweep().clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
    }

    private func readControls(_ image: UIImage) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Que prateleira é esta?").font(Theme.title(20))
            ShelfMap(
                modules: houses.first?.moduleCount ?? 4,
                shelves: houses.first?.shelfCount ?? 5,
                counts: books.shelfCounts,
                selected: target,
                onPick: { ref in target = ref }
            )
            .cozyCard()
            Button {
                read(image)
            } label: {
                if busy {
                    HStack(spacing: 8) {
                        ProgressView().tint(Theme.bg)
                        Text("Lendo as lombadas…")
                    }
                } else {
                    Label("Ler as lombadas", systemImage: "sparkles")
                }
            }
            .buttonStyle(CozyButtonStyle())
            .disabled(busy || target == nil || !ClaudeClient.hasKey)
            .opacity(target == nil ? 0.5 : 1)
            Button("Outra foto") { self.image = nil }
                .font(Theme.text(14, .semibold))
        }
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Confira antes de guardar", detail: "\(kept.count) de \(items.count)")
            Text("A ordem é a da foto, da esquerda para a direita.")
                .font(Theme.text(13))
                .foregroundStyle(Theme.muted)
            ForEach($items) { $item in
                row($item)
            }
            Button("Guardar \(kept.count) lombadas em \(target?.label ?? "")") { confirm() }
                .buttonStyle(CozyButtonStyle())
                .disabled(kept.isEmpty || target == nil)
            Button("Ler de novo") { items = [] }
                .font(Theme.text(14, .semibold))
        }
    }

    private func row(_ item: Binding<ShelfItem>) -> some View {
        let value = item.wrappedValue
        return HStack(spacing: 12) {
            Image(uiImage: value.crop)
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 96)
                .opacity(value.choice == .skip ? 0.3 : 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(value.title.isEmpty ? "Lombada sem leitura" : value.title)
                    .font(Theme.text(15, .semibold))
                    .lineLimit(2)
                if !value.author.isEmpty {
                    Text(value.author).font(Theme.text(12)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Menu {
                    ForEach(value.candidates) { match in
                        Button(match.book.title) { item.wrappedValue.choice = .book(match.book.uid) }
                    }
                    Button("Procurar no acervo…", systemImage: "magnifyingglass") { pickingFor = value.id }
                    Button("Livro novo", systemImage: "plus") { item.wrappedValue.choice = .new }
                    Button("Ignorar", systemImage: "eye.slash") { item.wrappedValue.choice = .skip }
                } label: {
                    Chip(text: choiceLabel(value), symbol: "chevron.up.chevron.down", selected: value.choice != .skip)
                }
            }
            Spacer(minLength: 0)
        }
        .cozyCard(padding: 10)
    }

    private func choiceLabel(_ item: ShelfItem) -> String {
        switch item.choice {
        case .skip: return "Ignorar"
        case .new: return "Livro novo"
        case .book(let uid):
            return item.candidates.first { $0.book.uid == uid }?.book.title ?? "Livro do acervo"
        }
    }

    private func read(_ image: UIImage) {
        busy = true
        note = nil
        Task {
            do {
                let spines = try await ClaudeClient.fromKeychain().readShelf(image)
                var used: Set<UUID> = []
                var built: [ShelfItem] = []
                for spine in spines {
                    let pad = 0.004
                    let x0 = max(0, Double(spine.x0) / 1000 - pad)
                    let y0 = max(0, Double(spine.y0) / 1000 - pad)
                    let x1 = min(1, Double(spine.x1) / 1000 + pad)
                    let y1 = min(1, Double(spine.y1) / 1000 + pad)
                    guard x1 > x0, y1 > y0,
                          let crop = image.cropped(to: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
                    else { continue }
                    let matches = Matcher.best(for: spine.title + " " + spine.author, in: books)
                    var choice: ShelfItem.Choice = spine.title.isEmpty ? .skip : .new
                    if let first = matches.first(where: { !used.contains($0.book.uid) }) {
                        choice = .book(first.book.uid)
                        used.insert(first.book.uid)
                    }
                    built.append(ShelfItem(crop: crop, title: spine.title, author: spine.author, candidates: matches, choice: choice))
                }
                items = built
                if built.isEmpty { note = "Não encontrei lombadas nesta foto. Tente chegar mais perto." }
            } catch {
                note = error.localizedDescription
            }
            busy = false
        }
    }

    private func confirm() {
        guard let target else { return }
        var pool = books
        var saved = 0
        for item in items {
            let book: Book
            switch item.choice {
            case .skip:
                continue
            case .new:
                book = Book(title: item.title, author: item.author)
                ctx.insert(book)
            case .book(let uid):
                guard let found = books.first(where: { $0.uid == uid }) else { continue }
                book = found
            }
            book.spineImage = item.crop.spineData()
            book.display = .photo
            Shelving.place(book, at: target, lying: false, among: pool)
            if !pool.contains(where: { $0.uid == book.uid }) { pool.append(book) }
            saved += 1
        }
        guard saved > 0 else { return }
        Game.award(.spine, "\(saved) lombadas em \(target.label)", times: saved, ctx: ctx, app: app)
        app.showScan = false
        app.tab = .shelf
    }
}

/// Faixa de luz que varre a foto enquanto a leitura acontece.
struct ScanSweep: View {
    var body: some View {
        GeometryReader { geo in
            LinearGradient(colors: [.clear, Theme.amber.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.3)
                .phaseAnimator([0.0, 1.0]) { view, phase in
                    view.offset(x: geo.size.width * (CGFloat(phase) * 1.3 - 0.3))
                } animation: { _ in
                    .easeInOut(duration: 1.4)
                }
        }
        .allowsHitTesting(false)
    }
}
