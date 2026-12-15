import SwiftUI
import SwiftData

/// Fotografar uma lombada: escolher a foto, ajustar os cantos, endireitar e ligar ao livro.
struct SpineCaptureView: View {
    /// Quando vem da ficha, o livro já é conhecido.
    var book: Book?

    private enum Step { case pick, adjust, assign }

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Query private var books: [Book]

    @State private var step: Step = .pick
    @State private var image: UIImage?
    @State private var quad = Quad.inset
    @State private var straight: UIImage?
    @State private var suggestions: [BookMatch] = []
    @State private var chosen: Book?
    @State private var newTitle = ""
    @State private var newAuthor = ""
    @State private var busy = false
    @State private var note: String?
    @State private var showPicker = false
    @State private var placing: Book?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch step {
                case .pick: pickStep
                case .adjust: adjustStep
                case .assign: assignStep
                }
            }
            .padding(20)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: step)
        }
        .cozyScreen()
        .navigationTitle("Lombada")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPicker) {
            BookPickerView(title: "De qual livro é?") { picked in chosen = picked }
        }
        .sheet(item: $placing, onDismiss: { dismiss() }) { book in
            PlacePickerView(books: [book])
        }
    }

    // MARK: 1. Foto

    private var pickStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(book.map { "Lombada de \($0.title)" } ?? "Fotografe a lombada")
                .font(Theme.title(24))
            Text("Chegue perto, com a lombada inteira no quadro. Depois é só acertar os quatro cantos.")
                .font(Theme.text(15))
                .foregroundStyle(Theme.muted)
            ImageSourceButtons(cameraTitle: "Fotografar a lombada") { picked in
                image = picked
                quad = .inset
                step = .adjust
                Task {
                    if let detected = await SpineVision.detectQuad(in: picked) {
                        withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { quad = detected }
                    }
                }
            }
        }
    }

    // MARK: 2. Cantos

    @ViewBuilder
    private var adjustStep: some View {
        if let image {
            Text("Ajuste os quatro cantos").font(Theme.title(22))
            Text("O Folium tenta achar a lombada sozinho. Arraste os pontos se precisar.")
                .font(Theme.text(14))
                .foregroundStyle(Theme.muted)
            CornerAdjustView(image: image, quad: $quad)
                .frame(height: 440)
                .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 18))
            HStack(spacing: 10) {
                Button("Outra foto") { step = .pick }
                    .buttonStyle(CozyButtonStyle(filled: false, wide: false))
                Button {
                    straighten(image)
                } label: {
                    Label("Endireitar", systemImage: "perspective")
                }
                .buttonStyle(CozyButtonStyle())
            }
        }
    }

    // MARK: 3. Livro

    @ViewBuilder
    private var assignStep: some View {
        if let straight {
            HStack(alignment: .bottom, spacing: 16) {
                Image(uiImage: straight)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 120, maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Ficou em pé?").font(Theme.title(20))
                    Button {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                            self.straight = straight.rotated(clockwise: true)
                        }
                    } label: {
                        Label("Girar", systemImage: "rotate.right")
                    }
                    .buttonStyle(CozyButtonStyle(filled: false, wide: false))
                    Button("Refazer os cantos") { step = .adjust }
                        .font(Theme.text(14, .semibold))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let book {
                Button("Guardar em \(book.title)") { save(to: book) }
                    .buttonStyle(CozyButtonStyle())
            } else {
                chooser
            }
            if let note {
                Text(note).font(Theme.text(13)).foregroundStyle(Theme.clay)
            }
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "De qual livro é?")
            if busy {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.amber)
                    Text("Lendo a lombada…").font(Theme.text(14)).foregroundStyle(Theme.muted)
                }
            }
            ForEach(suggestions) { match in
                Button {
                    chosen = match.book
                } label: {
                    HStack {
                        BookRow(book: match.book)
                        Image(systemName: chosen?.uid == match.book.uid ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Theme.amber)
                    }
                    .cozyCard(padding: 12)
                }
                .buttonStyle(PressStyle(scale: 0.98))
            }
            if let chosen, !suggestions.contains(where: { $0.book.uid == chosen.uid }) {
                BookRow(book: chosen).cozyCard(padding: 12)
            }
            HStack(spacing: 10) {
                Button {
                    showPicker = true
                } label: {
                    Label("Procurar no acervo", systemImage: "magnifyingglass")
                }
                .buttonStyle(CozyButtonStyle(filled: false))
                if ClaudeClient.hasKey {
                    Button {
                        askClaude()
                    } label: {
                        Label("Ler com IA", systemImage: "sparkles")
                    }
                    .buttonStyle(CozyButtonStyle(filled: false, wide: false))
                    .disabled(busy)
                }
            }
            if let chosen {
                Button("Guardar em \(chosen.title)") { save(to: chosen) }
                    .buttonStyle(CozyButtonStyle())
            }

            SectionTitle(text: "Ou é um livro novo")
            TextField("Título", text: $newTitle)
                .textFieldStyle(.plain)
                .padding(12)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
            TextField("Autor", text: $newAuthor)
                .textFieldStyle(.plain)
                .padding(12)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
            Button("Criar e guardar") {
                let created = Book(title: newTitle.trimmingCharacters(in: .whitespaces), author: newAuthor.trimmingCharacters(in: .whitespaces))
                ctx.insert(created)
                save(to: created)
            }
            .buttonStyle(CozyButtonStyle(filled: false))
            .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    // MARK: Ações

    private func straighten(_ source: UIImage) {
        guard var result = Straighten.correct(source, quad: quad) else {
            note = "Não consegui endireitar. Tente ajustar os cantos de novo."
            return
        }
        // Lombada fotografada deitada: põe em pé.
        if result.size.width > result.size.height * 1.15 {
            result = result.rotated(clockwise: false)
        }
        straight = result
        note = nil
        step = .assign
        if book == nil { readOnDevice(result) }
    }

    /// Leitura no próprio aparelho, sem internet.
    private func readOnDevice(_ picture: UIImage) {
        busy = true
        Task {
            let text = await SpineVision.readText(in: picture)
            let matches = Matcher.best(for: text, in: books)
            busy = false
            withAnimation { suggestions = matches }
            if chosen == nil, let first = matches.first, first.score >= 0.75 { chosen = first.book }
            if matches.isEmpty && newTitle.isEmpty {
                note = "Não reconheci o título sozinho. Procure no acervo ou crie um livro novo."
            }
        }
    }

    private func askClaude() {
        guard let straight else { return }
        busy = true
        note = nil
        Task {
            do {
                let reading = try await ClaudeClient.fromKeychain().readSpine(straight)
                let matches = Matcher.best(for: reading.title + " " + reading.author, in: books)
                withAnimation { suggestions = matches }
                if let first = matches.first {
                    chosen = first.book
                } else {
                    newTitle = reading.title
                    newAuthor = reading.author
                    note = "Li \"\(reading.title)\", mas não achei no acervo. Dá para criar como livro novo."
                }
            } catch {
                note = error.localizedDescription
            }
            busy = false
        }
    }

    private func save(to target: Book) {
        guard let data = straight?.spineData() else { return }
        target.spineImage = data
        target.display = .photo
        Game.award(.spine, "Lombada guardada", ctx: ctx, app: app)
        if target.isPlaced {
            dismiss()
        } else {
            placing = target
        }
    }
}
