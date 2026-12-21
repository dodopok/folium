import SwiftUI

/// Chooses which books belong to a collection.
struct CollectionBooksPicker: View {
    @Environment(LibraryStore.self) private var library
    @State var collection: BookCollection
    @State private var query = ""

    var body: some View {
        SheetScaffold(title: collection.name, confirmTitle: "Guardar", onConfirm: { library.save(collection) }) {
            SearchField(prompt: "Título ou autor", text: $query, background: .field).padding(.horizontal, 18)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(query.trimmed.isEmpty ? library.books : library.search(query)) { book in
                        row(book, isSelected: collection.contains(book))
                    }
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func row(_ book: Book, isSelected: Bool) -> some View {
        Button {
            Haptics.selection()
            collection.toggle(book)
        } label: {
            HStack(spacing: 12) {
                BookCover(book: book, width: 34).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(BookTitle.compact(book.title)).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                    Text(book.authorOrPlaceholder)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                IconView(.check, size: 14, weight: 3)
                    .foregroundStyle(isSelected ? .black : .clear)
                    .frame(width: 24, height: 24)
                    .background(isSelected ? Color.white : .field, in: Circle())
                    .animation(.quick, value: isSelected)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Chooses which collections a book belongs to.
struct BookCollectionsSheet: View {
    @Environment(LibraryStore.self) private var library
    let book: Book
    @State private var newName = ""

    var body: some View {
        SheetScaffold(title: "Coleções") {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(library.collections) { row($0) }
                    HStack(spacing: 10) {
                        TextField(
                            "", text: $newName, prompt: Text("Nova coleção").foregroundStyle(Color.textTertiary)
                        )
                        .font(.system(size: 17))
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .background(Color.field, in: RoundedRectangle(cornerRadius: 12))
                        Button("Criar") {
                            Haptics.success()
                            withAnimation(.sheet) {
                                library.save(BookCollection(name: newName.trimmed, bookIDs: [book.id]))
                            }
                            newName = ""
                        }
                        .font(.system(size: 16, weight: .semibold))
                        .buttonStyle(.pressable)
                        .disabled(newName.trimmed.isEmpty)
                        .opacity(newName.trimmed.isEmpty ? 0.4 : 1)
                        .animation(.quick, value: newName.trimmed.isEmpty)
                    }
                    .padding(.top, 16)
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ collection: BookCollection) -> some View {
        let isSelected = collection.contains(book)
        return Button {
            Haptics.selection()
            var updated = collection
            updated.toggle(book)
            library.save(updated)
        } label: {
            HStack {
                Text(collection.name)
                Spacer()
                IconView(.check, size: 18, weight: 2.4)
                    .opacity(isSelected ? 1 : 0)
                    .scaleEffect(isSelected ? 1 : 0.5)
                    .animation(.quick, value: isSelected)
            }
            .font(.system(size: 17))
            .frame(minHeight: 54)
            .bottomSeparator(.separatorRaised)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
