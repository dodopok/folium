import SwiftUI
import SwiftData

/// Escolhe estante e prateleira para um ou mais livros.
struct PlacePickerView: View {
    var books: [Book]
    var onDone: (() -> Void)?

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Query private var all: [Book]
    @Query private var houses: [Household]
    @State private var selected: ShelfRef?
    @State private var lying = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(books.count == 1 ? (books.first?.title ?? "") : "\(books.count) livros")
                        .font(Theme.title(22))
                    Text("Toque na prateleira onde o livro mora. O número mostra quantos já estão lá.")
                        .font(Theme.text(14))
                        .foregroundStyle(Theme.muted)

                    ShelfMap(
                        modules: houses.first?.moduleCount ?? 4,
                        shelves: houses.first?.shelfCount ?? 5,
                        counts: all.shelfCounts,
                        selected: selected,
                        onPick: { ref in selected = ref }
                    )
                    .cozyCard()
                    .sensoryFeedback(.selection, trigger: selected)

                    Toggle(isOn: $lying) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Deitado sobre a fileira").font(Theme.text(16, .semibold))
                            Text("Para os livros que ficam por cima dos outros.")
                                .font(Theme.text(13))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .tint(Theme.amber)
                    .cozyCard()

                    Button(selected.map { "Colocar em \($0.label)" } ?? "Escolha uma prateleira") {
                        confirm()
                    }
                    .buttonStyle(CozyButtonStyle())
                    .disabled(selected == nil)
                    .opacity(selected == nil ? 0.5 : 1)
                }
                .padding(20)
            }
            .cozyScreen()
            .navigationTitle("Onde ele mora?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }

    private func confirm() {
        guard let selected else { return }
        var pool = all
        for book in books {
            let wasInBox = !book.isPlaced
            Shelving.place(book, at: selected, lying: lying, among: pool)
            if !pool.contains(where: { $0.uid == book.uid }) { pool.append(book) }
            _ = wasInBox
        }
        Game.award(.place, books.count == 1 ? "Livro no lugar" : "\(books.count) livros no lugar", times: books.count, ctx: ctx, app: app)
        dismiss()
        onDone?()
    }
}
