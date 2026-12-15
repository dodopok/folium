import SwiftUI
import SwiftData

/// Os livros que vieram do Libib e ainda não têm endereço.
struct BoxView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Query(sort: \Book.title) private var books: [Book]
    @Query private var houses: [Household]
    @State private var query = ""
    @State private var target: ShelfRef?
    @State private var choosingTarget = false
    @State private var placing: Book?
    @State private var placedNow = 0

    private var boxed: [Book] {
        let needle = TextTools.fold(query.trimmingCharacters(in: .whitespaces))
        return books.filter { !$0.isPlaced && (needle.isEmpty || $0.haystack.contains(needle)) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    quickTarget.listRowBackground(Theme.panel)
                }
                Section {
                    ForEach(boxed) { book in
                        HStack {
                            NavigationLink(value: book) { BookRow(book: book) }
                            Button {
                                put(book)
                            } label: {
                                Image(systemName: target == nil ? "arrow.up.right" : "plus")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Theme.bg)
                                    .frame(width: 36, height: 36)
                                    .background(Theme.amber, in: Circle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Colocar na estante")
                        }
                        .listRowBackground(Theme.panel)
                    }
                } header: {
                    Text("\(boxed.count) na caixa").font(Theme.text(13)).foregroundStyle(Theme.muted)
                }
            }
            .listStyle(.insetGrouped)
            .animation(.snappy, value: boxed.count)
            .cozyScreen()
            .overlay {
                if boxed.isEmpty {
                    ContentUnavailableView(
                        query.isEmpty ? "Caixa vazia" : "Nada com esse nome",
                        systemImage: "shippingbox",
                        description: Text(query.isEmpty ? "Todos os livros já têm lugar na estante." : "Tente outro pedaço do título.")
                    )
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar na caixa")
            .navigationTitle("Caixa do Libib")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Book.self) { BookDetailView(book: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { finish() } }
            }
            .sheet(isPresented: $choosingTarget) { TargetPickerView(selected: $target) }
            .sheet(item: $placing) { book in PlacePickerView(books: [book]) }
            .sensoryFeedback(.impact(weight: .light), trigger: placedNow)
        }
    }

    /// Com um destino fixo, cada toque no + guarda o livro direto, na ordem.
    private var quickTarget: some View {
        Button {
            choosingTarget = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "bolt.fill").foregroundStyle(Theme.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(target.map { "Guardando em \($0.label)" } ?? "Arrumar uma prateleira de uma vez")
                        .font(Theme.text(15, .bold))
                        .foregroundStyle(Theme.cream)
                    Text(target == nil
                         ? "Escolha a prateleira e toque nos livros na ordem em que estão."
                         : "\(placedNow) guardados agora. Toque para trocar de prateleira.")
                        .font(Theme.text(12))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
            }
        }
    }

    private func put(_ book: Book) {
        guard let target else {
            placing = book
            return
        }
        Shelving.place(book, at: target, lying: false, among: books)
        placedNow += 1
    }

    private func finish() {
        if placedNow > 0 {
            Game.award(.place, "\(placedNow) livros saíram da caixa", times: placedNow, ctx: ctx, app: app)
        }
        dismiss()
    }
}

struct TargetPickerView: View {
    @Binding var selected: ShelfRef?
    @Environment(\.dismiss) private var dismiss
    @Query private var all: [Book]
    @Query private var houses: [Household]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Qual prateleira você está arrumando?")
                    .font(Theme.title(20))
                ShelfMap(
                    modules: houses.first?.moduleCount ?? 4,
                    shelves: houses.first?.shelfCount ?? 5,
                    counts: all.shelfCounts,
                    selected: selected,
                    onPick: { ref in
                        selected = ref
                        dismiss()
                    }
                )
                .cozyCard()
                Button("Sem destino fixo") {
                    selected = nil
                    dismiss()
                }
                .buttonStyle(CozyButtonStyle(filled: false))
                Spacer()
            }
            .padding(20)
            .cozyScreen()
            .navigationTitle("Destino")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}
