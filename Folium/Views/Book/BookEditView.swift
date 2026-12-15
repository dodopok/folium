import SwiftUI
import SwiftData

struct BookEditView: View {
    @Bindable var book: Book
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Livro") {
                    TextField("Título", text: $book.title, axis: .vertical)
                    TextField("Autor", text: $book.author)
                    TextField("Editora", text: $book.publisher)
                    TextField("Ano", text: $book.year).keyboardType(.numberPad)
                    TextField("ISBN", text: $book.isbn).keyboardType(.numbersAndPunctuation)
                }
                .listRowBackground(Theme.panel)
                Section("Organização") {
                    TextField("Tags, separadas por vírgula", text: $book.tagsRaw, axis: .vertical)
                    Toggle("É gibi ou quadrinho", isOn: $book.isComic).tint(Theme.amber)
                    Stepper("Páginas: \(book.pages)", value: $book.pages, in: 0...3000, step: 10)
                }
                .listRowBackground(Theme.panel)
                Section("Anotações") {
                    TextField("Anotações", text: $book.notes, axis: .vertical).lineLimit(3...8)
                }
                .listRowBackground(Theme.panel)
            }
            .cozyScreen()
            .navigationTitle("Editar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Pronto") { dismiss() } }
            }
        }
    }
}

/// Escolhe um livro do acervo. Usado para ligar uma lombada a um livro e para marcar raridades.
struct BookPickerView: View {
    var title: String
    var prompt = "Título, autor ou tag"
    var filter: (Book) -> Bool = { _ in true }
    var onPick: (Book) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Book.title) private var books: [Book]
    @State private var query = ""

    private var results: [Book] {
        let needle = TextTools.fold(query.trimmingCharacters(in: .whitespaces))
        return books.filter { filter($0) && (needle.isEmpty || $0.haystack.contains(needle)) }
    }

    var body: some View {
        NavigationStack {
            List(results) { book in
                Button {
                    onPick(book)
                    dismiss()
                } label: {
                    BookRow(book: book)
                }
                .listRowBackground(Theme.panel)
            }
            .listStyle(.insetGrouped)
            .cozyScreen()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
        }
    }
}
