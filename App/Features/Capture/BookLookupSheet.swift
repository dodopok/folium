import SwiftUI

/// Finds a book without a photo: by title, author or ISBN, or typing everything.
struct BookLookupSheet: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.bookIdentifier) private var identifier
    @Environment(\.dismiss) private var dismiss
    /// Title already read from the photo, to start a new book with.
    var suggestedTitle = ""
    let onProposal: (BookProposal) -> Void
    @State private var query = ""
    @State private var isLookingUp = false
    @State private var showsEditor = false
    @FocusState private var isFocused: Bool

    private static let maximumResults = 40

    var body: some View {
        SheetScaffold(title: "Qual é o livro?") {
            VStack(spacing: 12) {
                SearchField(prompt: "Título, autor ou ISBN", text: $query, background: .field).focused($isFocused)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if let isbn = ISBN(query) { isbnRow(isbn).transition(.opacity) }
                        ForEach(library.search(query).prefix(Self.maximumResults)) { result($0) }
                        ListRow(icon: .plus, title: "Cadastrar um livro novo") { showsEditor = true }
                    }
                    .padding(.bottom, 24)
                    .animation(.quick, value: query)
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .padding(.horizontal, 18)
        }
        .onAppear { isFocused = true }
        .sheet(isPresented: $showsEditor) {
            BookEditor(book: draft, title: "Livro novo") { finish(BookProposal(book: $0, match: .new)) }
        }
    }

    private var draft: Book {
        let isTitle = ISBN(query) == nil && !query.trimmed.isEmpty
        return Book(title: isTitle ? query.trimmed.capitalizingFirstLetter : suggestedTitle)
    }

    private func result(_ book: Book) -> some View {
        Button {
            finish(BookProposal(book: book, match: .owned))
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
                if let shelf = book.placement?.shelf { Badge(text: shelf.shortName) }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 8)
            .bottomSeparator(.separatorRaised)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
    }

    private func isbnRow(_ isbn: ISBN) -> some View {
        Button {
            lookUp(isbn)
        } label: {
            HStack(spacing: 12) {
                IconView(.barcode, size: 22).frame(width: 34)
                Text(isLookingUp ? "Procurando" : "Procurar este ISBN").contentTransition(.opacity)
                Spacer()
                ProgressView().tint(.white).opacity(isLookingUp ? 1 : 0)
            }
            .font(.system(size: 16, weight: .semibold))
            .frame(minHeight: 54)
            .bottomSeparator(.separatorRaised)
        }
        .buttonStyle(.row)
        .disabled(isLookingUp)
        .animation(.quick, value: isLookingUp)
    }

    private func lookUp(_ isbn: ISBN) {
        guard let identifier else { return }
        isLookingUp = true
        Task {
            finish(await identifier.identify(isbn))
            isLookingUp = false
        }
    }

    private func finish(_ proposal: BookProposal) {
        dismiss()
        onProposal(proposal)
    }
}
