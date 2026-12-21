import SwiftUI

struct BookEditor: View {
    @State var book: Book
    let title: String
    let onSave: (Book) -> Void

    var body: some View {
        SheetScaffold(
            title: title, confirmTitle: "Guardar", canConfirm: !book.title.trimmed.isEmpty, onConfirm: save
        ) {
            ScrollView {
                VStack(spacing: 16) {
                    LabeledField(label: "Título", text: $book.title, maximumLines: 4)
                    LabeledField(label: "Autor", text: $book.author)
                    LabeledField(label: "Editora", text: $book.publisher)
                    HStack(spacing: 12) {
                        LabeledField(label: "Ano", text: $book.year, keyboard: .numberPad)
                        LabeledField(label: "Páginas", text: $book.pages, keyboard: .numberPad)
                    }
                    LabeledField(label: "ISBN", text: $book.isbn, keyboard: .numbersAndPunctuation)
                    Toggle("Livro anglicano", isOn: $book.isAnglican)
                        .font(.system(size: 17))
                        .tint(Color.success)
                        .padding(.horizontal, 14)
                        .frame(height: 50)
                        .background(Color.field, in: RoundedRectangle(cornerRadius: 12))
                    LabeledField(label: "Sobre o livro", text: $book.summary, maximumLines: 12)
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func save() {
        var edited = book
        edited.title = book.title.trimmed
        edited.author = book.author.trimmed
        edited.publisher = book.publisher.trimmed
        // Keeps what was typed when it is not a valid ISBN: old books have all sorts of codes.
        edited.isbn = ISBN(book.isbn)?.value ?? book.isbn.trimmed
        onSave(edited)
    }
}
