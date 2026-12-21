import SwiftUI

struct BookGroupScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    let group: BookGroup
    let transition: Namespace.ID
    @State private var isPickingBooks = false
    @State private var isRenaming = false
    @State private var isConfirmingDeletion = false
    @State private var name = ""

    /// Only collections created by the family can be changed.
    private var collection: BookCollection? {
        guard case .collection(let id) = group else { return nil }
        return library.collection(id)
    }

    var body: some View {
        let books = group.books(in: library)
        VStack(spacing: 12) {
            PushedHeader(title: group.name(in: library), detail: counted(books.count, "livro", "livros"))
                .overlay(alignment: .topTrailing) {
                    if collection != nil { menu.padding(.trailing, 16).padding(.top, 4) }
                }
            ScrollView {
                if books.isEmpty { EmptyMessage(title: "Nenhum livro ainda") }
                CoverGrid(books: books, transitionPrefix: "grid", transition: transition).padding(.horizontal, 16)
                if collection != nil {
                    PillButton(
                        title: "Escolher os livros", height: 48, prominence: books.isEmpty ? .primary : .secondary
                    ) { isPickingBooks = true }
                    .padding(16)
                }
                Color.clear.frame(height: 90)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(.white)
        .sheet(isPresented: $isPickingBooks) { if let collection { CollectionBooksPicker(collection: collection) } }
        .alert("Nome da coleção", isPresented: $isRenaming) {
            TextField("Nome", text: $name)
            Button("Cancelar", role: .cancel) {}
            Button("Guardar", action: rename)
        }
        .confirmationDialog("Excluir a coleção?", isPresented: $isConfirmingDeletion, titleVisibility: .visible) {
            Button("Excluir", role: .destructive, action: delete)
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Os livros continuam na biblioteca.")
        }
    }

    private var menu: some View {
        Menu {
            Button("Escolher os livros") { isPickingBooks = true }
            Button("Renomear") {
                name = group.name(in: library)
                isRenaming = true
            }
            Button("Excluir a coleção", role: .destructive) { isConfirmingDeletion = true }
        } label: {
            CircleButtonLabel(icon: .more, iconWeight: 2.8)
        }
        .accessibilityLabel("Mais opções")
    }

    private func rename() {
        guard var collection, !name.trimmed.isEmpty else { return }
        collection.name = name.trimmed
        library.save(collection)
    }

    private func delete() {
        guard let collection else { return }
        dismiss()
        library.delete(collection.id)
    }
}
