import SwiftUI

/// Finds a book without a photo: in the library, on the internet, or typing everything.
struct BookLookupSheet: View {
    enum Scope: String, Identifiable {
        case everything
        /// Already known not to be in the library.
        case newBook

        var id: String { rawValue }
    }

    private enum OnlineStatus { case idle, searching, finished, failed }

    @Environment(LibraryStore.self) private var library
    @Environment(\.bookIdentifier) private var identifier
    @Environment(\.dismiss) private var dismiss
    private let scope: Scope
    /// What was read from the photo, to start the search and the new book with.
    private let suggestion: Book?
    private let onProposal: (BookProposal) -> Void
    @State private var query: String
    @State private var onlineBooks: [OnlineBook] = []
    @State private var onlineStatus = OnlineStatus.idle
    /// Changes to search again after a failure.
    @State private var attempt = 0
    @State private var lookup: Task<Void, Never>?
    /// The row that is loading: an online book, or the typed ISBN.
    @State private var loadingID: String?
    @State private var editedBook: Book?
    @FocusState private var isFocused: Bool

    private static let maximumResults = 40
    private static let shortestQuery = 3
    private static let typingPause = Duration.milliseconds(500)

    init(scope: Scope = .everything, suggestion: Book? = nil, onProposal: @escaping (BookProposal) -> Void) {
        self.scope = scope
        self.suggestion = suggestion
        self.onProposal = onProposal
        let words = [suggestion?.title, suggestion?.mainAuthor].compactMap { $0?.trimmed }.filter { !$0.isEmpty }
        _query = State(initialValue: words.joined(separator: " "))
    }

    var body: some View {
        SheetScaffold(title: scope == .newBook ? "Livro novo" : "Qual é o livro?") {
            VStack(spacing: 12) {
                SearchField(prompt: "Título, autor ou ISBN", text: $query, background: .field).focused($isFocused)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if let isbn = ISBN(query) { isbnRow(isbn).transition(.opacity) }
                        if !ownedBooks.isEmpty {
                            SectionTitle("Na sua lista").padding(.top, 8)
                            ForEach(ownedBooks) { result($0) }
                        }
                        onlineSection
                        ListRow(icon: .plus, title: "Preencher os dados à mão") { editedBook = draft }
                    }
                    .padding(.bottom, 24)
                    .animation(.quick, value: query)
                    .animation(.quick, value: onlineBooks)
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .padding(.horizontal, 18)
        }
        .onAppear { isFocused = query.isEmpty }
        .onDisappear { lookup?.cancel() }
        .task(id: "\(attempt)|\(query.trimmed)") { await searchOnline() }
        .sheet(item: $editedBook) { book in
            BookEditor(book: book, title: "Livro novo") { finish(BookProposal(book: $0, match: .new)) }
        }
    }

    private var ownedBooks: [Book] {
        scope == .newBook ? [] : Array(library.search(query).prefix(Self.maximumResults))
    }

    private var draft: Book {
        // What was read from the photo is only a guess once something else is typed.
        if let suggestion, query.trimmed.isEmpty || isStillSuggested(suggestion) { return suggestion }
        guard ISBN(query) == nil else { return Book(title: "") }
        return Book(title: query.trimmed.capitalizingFirstLetter)
    }

    private func isStillSuggested(_ book: Book) -> Bool {
        !book.title.normalized.isEmpty && query.normalized.hasPrefix(book.title.normalized)
    }

    // MARK: - Internet

    @ViewBuilder
    private var onlineSection: some View {
        if onlineStatus != .idle {
            HStack {
                SectionTitle("Na internet")
                Spacer()
                ProgressView().tint(.white).opacity(onlineStatus == .searching ? 1 : 0)
            }
            .padding(.top, 16)
            ForEach(onlineBooks) { onlineResult($0) }
            if onlineStatus == .failed {
                ListRow(icon: .search, title: "A busca na internet falhou. Tentar de novo") { attempt += 1 }
            } else if onlineStatus == .finished, onlineBooks.isEmpty {
                Text("Nada encontrado. Tente só o título, ou o ISBN que fica junto do código de barras.")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.textSecondary)
                    .padding(.vertical, 12)
            }
        }
    }

    /// Waits for a pause in the typing. Each new letter cancels the search before it.
    private func searchOnline() async {
        let text = query.trimmed
        guard let identifier, ISBN(text) == nil, text.count >= Self.shortestQuery else {
            onlineBooks = []
            onlineStatus = .idle
            return
        }
        onlineStatus = .searching
        do {
            try await Task.sleep(for: Self.typingPause)
            let found = try await identifier.search(text)
            try Task.checkCancellation()
            onlineBooks = found
            onlineStatus = .finished
        } catch {
            guard !Task.isCancelled else { return }
            onlineBooks = []
            onlineStatus = .failed
        }
    }

    private func onlineResult(_ book: OnlineBook) -> some View {
        let edition = [book.details.publisher, book.details.year].filter { !$0.isEmpty }.joined(separator: ", ")
        return Button {
            choose(book.id) { await $0.proposal(for: book) }
        } label: {
            HStack(spacing: 12) {
                AsyncImage(url: book.coverURL) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.field
                }
                .frame(width: 34, height: 51)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(BookTitle.compact(book.details.title)).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                    Text(book.details.author.isEmpty ? "Autor não informado" : book.details.author)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                    if !edition.isEmpty {
                        Text(edition).font(.system(size: 14)).foregroundStyle(Color.textTertiary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                ProgressView().tint(.white).opacity(loadingID == book.id ? 1 : 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 8)
            .bottomSeparator(.separatorRaised)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .disabled(loadingID != nil)
    }

    // MARK: - Library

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

    // MARK: - ISBN

    private func isbnRow(_ isbn: ISBN) -> some View {
        let isLoading = loadingID == isbn.value
        return Button {
            choose(isbn.value) { await $0.identify(isbn) }
        } label: {
            HStack(spacing: 12) {
                IconView(.barcode, size: 22).frame(width: 34)
                Text(isLoading ? "Procurando" : "Procurar este ISBN").contentTransition(.opacity)
                Spacer()
                ProgressView().tint(.white).opacity(isLoading ? 1 : 0)
            }
            .font(.system(size: 16, weight: .semibold))
            .frame(minHeight: 54)
            .bottomSeparator(.separatorRaised)
        }
        .buttonStyle(.row)
        .disabled(loadingID != nil)
        .animation(.quick, value: isLoading)
    }

    // MARK: - Choosing

    private func choose(_ id: String, _ load: @escaping @MainActor (BookIdentifier) async -> BookProposal) {
        guard let identifier else { return }
        loadingID = id
        lookup = Task {
            let proposal = await load(identifier)
            // The sheet may have been closed in the meantime.
            guard !Task.isCancelled else { return }
            loadingID = nil
            if proposal.book.title.isEmpty {
                // No source knows this ISBN, so the rest has to be typed.
                editedBook = proposal.book
            } else {
                finish(proposal)
            }
        }
    }

    private func finish(_ proposal: BookProposal) {
        dismiss()
        onProposal(proposal)
    }
}
