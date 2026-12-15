import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// A mudança: traz o CSV exportado do Libib para a caixa.
struct ImportView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Query private var books: [Book]

    @State private var picking = false
    @State private var preview: LibibPreview?
    @State private var note: String?
    @State private var unpacked = 0
    @State private var working = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(Theme.clay)
                        .symbolEffect(.bounce, value: unpacked)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                    Text("A mudança do Libib").font(Theme.title(26))
                    Text("No Libib, exporte a biblioteca em CSV e salve em Arquivos. Os livros chegam aqui na caixa, com a ficha toda, e você vai dando um lugar a cada um.")
                        .font(Theme.text(15))
                        .foregroundStyle(Theme.muted)

                    if let preview {
                        summary(preview)
                    } else {
                        Button {
                            picking = true
                        } label: {
                            Label("Escolher o arquivo CSV", systemImage: "doc.badge.plus")
                        }
                        .buttonStyle(CozyButtonStyle())
                    }
                    if let note {
                        Text(note).font(Theme.text(14)).foregroundStyle(Theme.clay)
                    }
                }
                .padding(20)
            }
            .cozyScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                load(result)
            }
        }
    }

    private func summary(_ preview: LibibPreview) -> some View {
        let known = Set(books.map { LibibImporter.key(title: $0.title, author: $0.author, isbn: $0.isbn) })
        let fresh = preview.rows.filter { !known.contains(LibibImporter.key(title: $0.title, author: $0.author, isbn: $0.isbn)) }
        return VStack(alignment: .leading, spacing: 12) {
            stat("\(preview.rows.count)", "livros no arquivo", "books.vertical.fill", Theme.amber)
            stat("\(fresh.count)", "novos para este acervo", "plus.circle.fill", Theme.sage)
            stat("\(preview.withoutISBN)", "sem ISBN", "barcode", Theme.muted)
            stat("\(preview.withoutPublisher)", "sem editora", "building.columns", Theme.muted)
            stat("\(preview.duplicatedPublishers)", "editoras com grafias diferentes", "wand.and.stars", Theme.muted)

            if working {
                ProgressView(value: Double(unpacked), total: Double(max(1, fresh.count)))
                    .tint(Theme.amber)
                Text("Desempacotando \(unpacked) de \(fresh.count)…")
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.muted)
                    .contentTransition(.numericText())
            } else {
                Button(fresh.isEmpty ? "Nada novo para trazer" : "Trazer \(fresh.count) livros para a caixa") {
                    unpack(fresh)
                }
                .buttonStyle(CozyButtonStyle())
                .disabled(fresh.isEmpty)
                Button("Escolher outro arquivo") { picking = true }
                    .font(Theme.text(14, .semibold))
            }
        }
        .cozyCard()
    }

    private func stat(_ value: String, _ label: String, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 26)
            Text(value).font(Theme.title(20, .bold)).frame(minWidth: 48, alignment: .leading)
            Text(label).font(Theme.text(14)).foregroundStyle(Theme.muted)
            Spacer()
        }
    }

    private func load(_ result: Result<URL, Error>) {
        note = nil
        guard case .success(let url) = result else {
            note = "Não consegui abrir o arquivo."
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            note = "Não consegui ler o arquivo."
            return
        }
        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        let parsed = LibibImporter.preview(csv: text)
        if parsed.rows.isEmpty {
            note = "Não achei livros neste arquivo. Ele precisa ser o CSV exportado do Libib, com a coluna title."
        } else {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { preview = parsed }
        }
    }

    private func unpack(_ rows: [LibibRow]) {
        working = true
        unpacked = 0
        Task {
            for (index, row) in rows.enumerated() {
                ctx.insert(LibibImporter.makeBook(row))
                if index % 12 == 0 {
                    withAnimation(.snappy) { unpacked = index + 1 }
                    try? await Task.sleep(for: .milliseconds(18))
                }
            }
            unpacked = rows.count
            try? ctx.save()
            working = false
            Game.award(.importLibib, "\(rows.count) livros chegaram na caixa", ctx: ctx, app: app)
            dismiss()
        }
    }
}

/// Junta as editoras escritas de jeitos diferentes numa grafia só.
struct PublisherCleanupView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Query private var books: [Book]
    @State private var chosen: [String: String] = [:]

    private var groups: [PublisherGroup] { Publishers.groups(books.map(\.publisher)) }

    var body: some View {
        NavigationStack {
            List {
                if groups.isEmpty {
                    ContentUnavailableView(
                        "Tudo arrumado",
                        systemImage: "checkmark.seal",
                        description: Text("Nenhuma editora aparece com mais de uma grafia.")
                    )
                    .listRowBackground(Color.clear)
                }
                ForEach(groups) { group in
                    Section {
                        ForEach(group.variants.sorted { $0.value > $1.value }, id: \.key) { variant in
                            let name = variant.key
                            let count = variant.value
                            Button {
                                chosen[group.key] = name
                            } label: {
                                HStack {
                                    Image(systemName: canonical(group) == name ? "largecircle.fill.circle" : "circle")
                                        .foregroundStyle(Theme.amber)
                                    Text(name).foregroundStyle(Theme.cream)
                                    Spacer()
                                    Text("\(count)").foregroundStyle(Theme.muted)
                                }
                            }
                        }
                    } header: {
                        Text("\(group.total) livros")
                    }
                    .listRowBackground(Theme.panel)
                }
                if !groups.isEmpty {
                    Section {
                        Button("Unificar \(groups.count) editoras") { apply() }
                            .buttonStyle(CozyButtonStyle())
                            .listRowBackground(Color.clear)
                    } footer: {
                        Text("Em cada grupo, todos os livros passam a usar a grafia marcada.")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .cozyScreen()
            .navigationTitle("Arrumar editoras")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
            }
        }
    }

    private func canonical(_ group: PublisherGroup) -> String {
        chosen[group.key] ?? group.canonical
    }

    private func apply() {
        let current = groups
        var changed = 0
        for group in current {
            let name = canonical(group)
            for book in books where !book.publisher.isEmpty && TextTools.publisherKey(book.publisher) == group.key && book.publisher != name {
                book.publisher = name
                changed += 1
            }
        }
        Game.award(.tidy, "\(changed) fichas com a editora arrumada", ctx: ctx, app: app)
        dismiss()
    }
}
