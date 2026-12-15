import SwiftUI
import SwiftData
import PhotosUI

struct BookDetailView: View {
    @Bindable var book: Book

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Query private var all: [Book]
    @Query private var houses: [Household]

    @State private var showPlace = false
    @State private var showEdit = false
    @State private var showSpine = false
    @State private var coverItem: PhotosPickerItem?
    @State private var confirmDelete = false
    @State private var busy = false
    @State private var note: String?
    @State private var storyDraft = ""
    @State private var editionDraft = ""
    @State private var appeared = false

    private var house: Household? { houses.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                addressCard
                lookCard
                readerCard
                rarityCard
                dataCard
                dangerCard
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .cozyScreen()
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Editar") { showEdit = true } }
        }
        .sheet(isPresented: $showPlace) { PlacePickerView(books: [book]) }
        .sheet(isPresented: $showEdit) { BookEditView(book: book) }
        .sheet(isPresented: $showSpine) { NavigationStack { SpineCaptureView(book: book) } }
        .confirmationDialog("Excluir este livro do acervo?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Excluir", role: .destructive) {
                ctx.delete(book)
                dismiss()
            }
        }
        .onChange(of: coverItem) { _, new in loadCover(new) }
        .onAppear {
            storyDraft = book.rarityWhy
            editionDraft = book.rarityEdition
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.1)) { appeared = true }
        }
        .sensoryFeedback(.selection, trigger: book.displayRaw)
        .sensoryFeedback(.selection, trigger: book.readerRaw)
    }

    // MARK: Topo

    private var hero: some View {
        VStack(spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                SpineView(book: book, height: 210)
                    .rotation3DEffect(.degrees(appeared ? 0 : -35), axis: (x: 0, y: 1, z: 0))
                if let cover = ImageCache.shared.image("cover-\(book.uid)", data: book.coverImage), book.display != .cover {
                    Image(uiImage: cover)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
                        .scaleEffect(appeared ? 1 : 0.85)
                        .opacity(appeared ? 1 : 0)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)

            LinearGradient(colors: [Color(hex: 0x2A211B), Color(hex: 0x0D0907)], startPoint: .top, endPoint: .bottom)
                .frame(height: 8)
                .clipShape(Capsule())
                .padding(.horizontal, 30)
                .padding(.top, -14)

            VStack(spacing: 6) {
                Text(book.title)
                    .font(Theme.title(24))
                    .multilineTextAlignment(.center)
                if !book.author.isEmpty {
                    Text(book.author).font(Theme.text(16)).foregroundStyle(Theme.muted)
                }
                let line = [book.publisher, book.year].filter { !$0.isEmpty }.joined(separator: " · ")
                if !line.isEmpty {
                    Text(line).font(Theme.text(13)).foregroundStyle(Theme.muted.opacity(0.8))
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Endereço

    private var addressCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(text: "Onde está")
            if book.isPlaced {
                HStack(spacing: 10) {
                    Image(systemName: "mappin.and.ellipse").foregroundStyle(Theme.sage)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.addressText).font(Theme.text(17, .bold))
                        Text(book.lying ? "Deitado sobre a fileira" : "\(Shelving.ordinal(of: book, among: all))º a partir da esquerda")
                            .font(Theme.text(13))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Button { nudge(-1) } label: { Image(systemName: "arrow.left") }
                        .buttonStyle(RoundIconStyle())
                        .accessibilityLabel("Mover para a esquerda")
                    Button { nudge(1) } label: { Image(systemName: "arrow.right") }
                        .buttonStyle(RoundIconStyle())
                        .accessibilityLabel("Mover para a direita")
                }
                ShelfMap(
                    modules: house?.moduleCount ?? 4,
                    shelves: house?.shelfCount ?? 5,
                    selected: ShelfRef(module: book.module, shelf: book.shelf)
                )
                HStack(spacing: 10) {
                    Button {
                        app.light(book)
                    } label: {
                        Label("Acender na estante", systemImage: "lightbulb.fill")
                    }
                    .buttonStyle(CozyButtonStyle())
                    Button("Mover") { showPlace = true }
                        .buttonStyle(CozyButtonStyle(filled: false, wide: false))
                }
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "shippingbox.fill").foregroundStyle(Theme.clay)
                    Text("Na caixa do Libib, ainda sem lugar.").font(Theme.text(15))
                }
                Button {
                    showPlace = true
                } label: {
                    Label("Colocar na estante", systemImage: "books.vertical.fill")
                }
                .buttonStyle(CozyButtonStyle())
            }
        }
        .cozyCard()
    }

    // MARK: Aparência

    private var lookCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(text: "Como aparece na estante")
            Picker("Exibição", selection: $book.displayRaw.animation(.spring(response: 0.4, dampingFraction: 0.7))) {
                ForEach(DisplayStyle.allCases) { style in
                    Text(style.label).tag(style.rawValue)
                }
            }
            .pickerStyle(.segmented)

            if book.display == .photo && book.spineImage == nil {
                Text("Ainda não há foto da lombada. Enquanto isso, ela aparece em texto.")
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.muted)
            }
            if book.display == .cover && book.coverImage == nil {
                Text("Ainda não há capa. Busque pelo ISBN ou escolha uma foto.")
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.muted)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Tamanho: \(Int(book.scale * 100))%").font(Theme.text(14, .semibold))
                Slider(value: $book.scale, in: 0.65...1.12, step: 0.01)
            }

            HStack(spacing: 10) {
                Button {
                    showSpine = true
                } label: {
                    Label(book.spineImage == nil ? "Fotografar lombada" : "Refazer lombada", systemImage: "camera.fill")
                }
                .buttonStyle(CozyButtonStyle())
                PhotosPicker(selection: $coverItem, matching: .images) {
                    Label("Capa", systemImage: "photo")
                }
                .buttonStyle(CozyButtonStyle(filled: false, wide: false))
            }
            if !book.isbn.isEmpty {
                Button {
                    fetchCover()
                } label: {
                    Label("Buscar a capa pelo ISBN", systemImage: "arrow.down.circle")
                }
                .buttonStyle(CozyButtonStyle(filled: false))
                .disabled(busy)
            }
            statusLine
        }
        .cozyCard()
    }

    @ViewBuilder
    private var statusLine: some View {
        if busy {
            HStack(spacing: 8) {
                ProgressView().tint(Theme.amber)
                Text("Buscando…").font(Theme.text(13)).foregroundStyle(Theme.muted)
            }
        } else if let note {
            Text(note).font(Theme.text(13)).foregroundStyle(Theme.clay)
        }
    }

    // MARK: Leitura

    private var readerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Quem está lendo?")
            Picker("Quem está lendo", selection: $book.readerRaw) {
                ForEach(Reader.allCases) { reader in
                    Text(house?.readerLabel(reader) ?? reader.rawValue).tag(reader.rawValue)
                }
            }
            .pickerStyle(.segmented)
        }
        .cozyCard()
    }

    // MARK: Raridade

    private var rarityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $book.isRare.animation(.spring(response: 0.4, dampingFraction: 0.75))) {
                Label("Raridade", systemImage: "crown.fill")
                    .font(Theme.title(20))
                    .foregroundStyle(book.isRare ? Theme.amber : Theme.cream)
            }
            .tint(Theme.amber)

            if book.isRare {
                TextField("Edição ou detalhe do exemplar", text: $editionDraft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(Theme.bg.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                Text("Por que é raro?").font(Theme.text(14, .semibold))
                TextEditor(text: $storyDraft)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 120)
                    .padding(8)
                    .background(Theme.bg.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                HStack(spacing: 10) {
                    Button("Guardar história") { saveStory() }
                        .buttonStyle(CozyButtonStyle())
                        .disabled(storyDraft == book.rarityWhy && editionDraft == book.rarityEdition)
                    Button {
                        draftStory()
                    } label: {
                        Label("Rascunho", systemImage: "sparkles")
                    }
                    .buttonStyle(CozyButtonStyle(filled: false, wide: false))
                    .disabled(busy)
                }
                Text("O rascunho é escrito pelo Claude com os dados do livro. Revise antes de guardar.")
                    .font(Theme.text(12))
                    .foregroundStyle(Theme.muted)
            }
        }
        .cozyCard()
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Theme.amber.opacity(book.isRare ? 0.7 : 0), lineWidth: 1.5)
        )
    }

    // MARK: Dados

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Ficha")
            field("ISBN", book.isbn.isEmpty ? "Sem ISBN" : book.isbn)
            if book.pages > 0 { field("Páginas", "\(book.pages)") }
            if !book.tags.isEmpty { field("Tags", book.tags.joined(separator: ", ")) }
            if !book.notes.isEmpty { field("Anotações", book.notes) }
            if !book.summary.isEmpty {
                Text(book.summary)
                    .font(Theme.text(14))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(8)
            }
            if !book.isbn.isEmpty {
                Button {
                    fixFromISBN()
                } label: {
                    Label("Corrigir os dados pelo ISBN", systemImage: "wand.and.stars")
                }
                .buttonStyle(CozyButtonStyle(filled: false))
                .disabled(busy)
            }
        }
        .cozyCard()
    }

    private func field(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(Theme.text(13, .semibold)).foregroundStyle(Theme.muted).frame(width: 84, alignment: .leading)
            Text(value).font(Theme.text(15)).textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    private var dangerCard: some View {
        VStack(spacing: 10) {
            if book.isPlaced {
                Button {
                    withAnimation { Shelving.unplace(book) }
                } label: {
                    Label("Retirar da estante (volta para a caixa)", systemImage: "shippingbox")
                }
                .buttonStyle(CozyButtonStyle(filled: false))
            }
            Button("Excluir do acervo", role: .destructive) { confirmDelete = true }
                .font(Theme.text(15, .semibold))
                .padding(.top, 4)
        }
    }

    // MARK: Ações

    private func nudge(_ delta: Int) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            Shelving.nudge(book, by: delta, among: all)
        }
    }

    private func loadCover(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                let first = book.coverImage == nil
                book.coverImage = image.coverData()
                if first { Game.award(.cover, "Capa guardada", ctx: ctx, app: app) }
            }
            coverItem = nil
        }
    }

    private func fetchCover() {
        busy = true
        note = nil
        Task {
            let data = await ISBNLookup.cover(for: book.isbn)
            busy = false
            if let data {
                let first = book.coverImage == nil
                book.coverImage = data
                if first { Game.award(.cover, "Capa encontrada", ctx: ctx, app: app) }
            } else {
                note = "Não achei capa para este ISBN. Dá para escolher uma foto."
            }
        }
    }

    private func fixFromISBN() {
        busy = true
        note = nil
        Task {
            let info = await ISBNLookup.find(book.isbn)
            busy = false
            guard let info else {
                note = "Não achei este ISBN no Google Books nem na Open Library."
                return
            }
            if !info.title.isEmpty { book.title = info.title }
            if !info.author.isEmpty { book.author = info.author }
            if !info.publisher.isEmpty { book.publisher = info.publisher }
            if !info.year.isEmpty { book.year = info.year }
            if info.pages > 0 { book.pages = info.pages }
            if book.summary.isEmpty { book.summary = info.summary }
            if book.coverImage == nil { book.coverImage = info.cover }
            Game.award(.isbn, "Ficha corrigida pelo ISBN", ctx: ctx, app: app)
        }
    }

    private func saveStory() {
        let first = book.rarityWhy.isEmpty && !storyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        book.rarityWhy = storyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        book.rarityEdition = editionDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if first {
            Game.award(.story, "História guardada", ctx: ctx, app: app)
        } else {
            app.celebrate("História atualizada", leaves: 0)
        }
    }

    private func draftStory() {
        busy = true
        note = nil
        Task {
            do {
                let client = try ClaudeClient.fromKeychain()
                let draft = try await client.rarityDraft(
                    title: book.title, author: book.author, publisher: book.publisher,
                    year: book.year, edition: editionDraft, notes: book.notes
                )
                withAnimation { storyDraft = draft }
            } catch {
                note = error.localizedDescription
            }
            busy = false
        }
    }
}

struct RoundIconStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(Theme.cream)
            .frame(width: 36, height: 36)
            .background(Theme.line, in: Circle())
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.5), value: configuration.isPressed)
    }
}
