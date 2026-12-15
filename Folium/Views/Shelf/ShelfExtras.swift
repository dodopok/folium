import SwiftUI
import SwiftData

/// Conferência: olhar a prateleira de verdade e marcar o que está lá.
struct ShelfCheckView: View {
    var ref: ShelfRef

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var app
    @Query private var all: [Book]
    @State private var missing: Set<UUID> = []

    private var row: [Book] { Shelving.books(all, in: ref) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(row) { book in
                        Button {
                            if missing.contains(book.uid) { missing.remove(book.uid) } else { missing.insert(book.uid) }
                        } label: {
                            HStack {
                                BookRow(book: book)
                                Image(systemName: missing.contains(book.uid) ? "questionmark.circle.fill" : "checkmark.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundStyle(missing.contains(book.uid) ? Theme.clay : Theme.sage)
                                    .contentTransition(.symbolEffect(.replace))
                            }
                        }
                        .listRowBackground(Theme.panel)
                    }
                } header: {
                    Text("Toque nos que você não achou").font(Theme.text(13)).foregroundStyle(Theme.muted)
                }
                Section {
                    Button(missing.isEmpty ? "Tudo no lugar" : "Concluir e mandar \(missing.count) para a caixa") {
                        conclude()
                    }
                    .buttonStyle(CozyButtonStyle())
                    .listRowBackground(Color.clear)
                    .disabled(row.isEmpty)
                }
            }
            .listStyle(.insetGrouped)
            .cozyScreen()
            .sensoryFeedback(.selection, trigger: missing)
            .navigationTitle(ref.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
        }
    }

    private func conclude() {
        let now = Date()
        for book in row {
            if missing.contains(book.uid) {
                Shelving.unplace(book)
            } else {
                book.lastSeenAt = now
            }
        }
        Game.award(.check, "\(ref.label) conferida", ctx: ctx, app: app)
        dismiss()
    }
}

/// Enfeites que a casa libera conforme sobe de nível.
struct DecorPickerView: View {
    var ref: ShelfRef

    @Environment(\.dismiss) private var dismiss
    @Query private var houses: [Household]

    private var house: Household? { houses.first }
    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Um enfeite para \(ref.label)")
                        .font(Theme.title(20))
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(Decor.all) { decor in
                            cell(decor)
                        }
                    }
                    if house?.decor[ref.id] != nil {
                        Button("Tirar o enfeite") { choose(nil) }
                            .buttonStyle(CozyButtonStyle(filled: false))
                    }
                }
                .padding(20)
            }
            .cozyScreen()
            .navigationTitle("Decorar")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private func cell(_ decor: Decor) -> some View {
        let level = house?.level ?? 1
        let unlocked = level >= decor.level
        let selected = house?.decor[ref.id] == decor.id
        return Button {
            choose(decor.id)
        } label: {
            VStack(spacing: 6) {
                Text(decor.emoji)
                    .font(.system(size: 40))
                    .grayscale(unlocked ? 0 : 1)
                    .opacity(unlocked ? 1 : 0.35)
                Text(decor.name)
                    .font(Theme.text(12, .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                if !unlocked {
                    Label("Nível \(decor.level)", systemImage: "lock.fill")
                        .font(Theme.text(11, .bold))
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 108)
            .padding(8)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(selected ? Theme.amber : Theme.line, lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(PressStyle())
        .disabled(!unlocked)
    }

    private func choose(_ id: String?) {
        guard let house else { return }
        var decor = house.decor
        decor[ref.id] = id
        house.decor = decor
        dismiss()
    }
}
