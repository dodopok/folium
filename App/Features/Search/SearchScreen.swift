import SwiftUI

struct SearchScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    let transition: Namespace.ID

    var body: some View {
        @Bindable var router = router
        let query = router.searchQuery
        let results = library.search(query)
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle("Buscar")
            SearchField(prompt: "Título, autor ou assunto", text: $router.searchQuery)
            ScrollView {
                Group {
                    if query.trimmed.isEmpty {
                        SearchSuggestions()
                    } else if results.isEmpty {
                        EmptyMessage(
                            title: "Nenhum livro encontrado",
                            detail: "Tente o sobrenome do autor ou uma palavra do título.")
                    } else {
                        SearchResults(books: results, query: query.trimmed, transition: transition)
                    }
                }
                .padding(.bottom, 100)
                .transition(.opacity)
                .animation(.quick, value: results.isEmpty)
                .animation(.quick, value: query.trimmed.isEmpty)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .keyboardDismissButton()
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var background = Color.surface
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            IconView(.search, size: 19).foregroundStyle(Color.textSecondary)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Color.textTertiary))
                .font(.system(size: 17))
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityLabel(prompt)
            Button {
                text = ""
            } label: {
                IconView(.close, size: 16).foregroundStyle(Color.textSecondary).frame(width: 44, height: 44)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Limpar busca")
            // Keeps its place, so the text does not move when it appears.
            .opacity(text.isEmpty ? 0 : 1)
            .scaleEffect(text.isEmpty ? 0.6 : 1)
            .allowsHitTesting(!text.isEmpty)
            .accessibilityHidden(text.isEmpty)
            .animation(.quick, value: text.isEmpty)
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(height: 48)
        .background(background, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        // The whole field answers, not only the line of text.
        .onTapGesture { isFocused = true }
    }
}

/// Shown before anything is typed: colours and subjects of this library.
private struct SearchSuggestions: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Pela cor da lombada").padding(.top, 8).padding(.bottom, 12)
            HStack(spacing: 7) {
                ForEach(BookTone.allCases) { tone in
                    Button {
                        Haptics.light()
                        router.highlight(.tone(tone))
                    } label: {
                        ToneSpine(tone: tone)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(tone.label)
                }
            }
            SectionTitle("Na sua biblioteca").padding(.top, 28).padding(.bottom, 2)
            ForEach(terms, id: \.self) { term in
                Button {
                    router.searchQuery = term
                } label: {
                    HStack {
                        Text(term)
                        Spacer()
                        Text("\(library.search(term).count)").foregroundStyle(Color.textTertiary)
                    }
                    .font(.system(size: 17))
                    .frame(minHeight: 52)
                    .bottomSeparator()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.row)
            }
        }
    }

    private var terms: [String] {
        var terms = library.prominentAuthors.prefix(5).map(\.name)
        if !library.anglicanBooks.isEmpty { terms.insert("Anglicanismo", at: min(1, terms.count)) }
        return terms
    }
}

private struct ToneSpine: View {
    let tone: BookTone

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color(hex: tone.hex))
            .frame(height: 86)
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.3), location: 0),
                        .init(color: .white.opacity(0.12), location: 0.14),
                        .init(color: .clear, location: 0.4),
                        .init(color: .black.opacity(0.3), location: 1),
                    ], startPoint: .leading, endPoint: .trailing
                )
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
    }
}

private struct SearchResults: View {
    @Environment(AppRouter.self) private var router
    let books: [Book]
    let query: String
    let transition: Namespace.ID

    private static let maximumRows = 120

    var body: some View {
        LazyVStack(spacing: 0) {
            summary.padding(.bottom, 8)
            ForEach(ranked.prefix(Self.maximumRows)) { book in
                BookRow(book: book, transitionPrefix: "search", transition: transition) {
                    if book.isPlaced {
                        router.locate(book.id)
                    } else {
                        router.openBook(book.id, from: "search" + book.id)
                    }
                }
            }
        }
    }

    /// Books that can be pointed at come first, then the ones with a cover.
    private var ranked: [Book] {
        func rank(_ book: Book) -> Int { (book.isPlaced ? 0 : 2) + (book.hasCover ? 0 : 1) }
        return books.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }

    private var summary: some View {
        let shelves = Set(books.compactMap { $0.placement?.shelf }.filter { !$0.isTop })
        return Button {
            router.highlight(.search(query))
        } label: {
            HStack(spacing: 16) {
                MiniBookcase(litShelves: shelves)
                VStack(alignment: .leading, spacing: 1) {
                    Text(counted(books.count, "livro", "livros")).font(.system(size: 17, weight: .semibold))
                        .contentTransition(.numericText())
                    Text(locationSummary(shelfCount: shelves.count))
                        .font(.system(size: 14))
                        .foregroundStyle(Color.textSecondary)
                }
                Spacer(minLength: 0)
                IconView(.chevron, size: 18).foregroundStyle(Color.textTertiary)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.pressable)
        .accessibilityHint("Mostra os livros acesos na estante")
        .animation(.quick, value: books.count)
    }

    private func locationSummary(shelfCount: Int) -> String {
        let placed = books.count(where: \.isPlaced)
        guard placed > 0 else { return "Lugar ainda não conferido" }
        let shelves = shelfCount == 0 ? "Em cima da estante" : "Em \(counted(shelfCount, "prateleira", "prateleiras"))"
        let missing = books.count - placed
        return missing == 0 ? shelves : "\(shelves), \(missing) sem lugar conferido"
    }
}

/// Book in a list: cover, title, author and shelf.
struct BookRow: View {
    let book: Book
    var coverWidth: CGFloat = 44
    let transitionPrefix: String
    let transition: Namespace.ID
    /// Extra line, such as the reasons of a rarity.
    var detail: String?
    /// What the family wrote about the book.
    var note = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                BookCover(book: book, width: coverWidth).accessibilityHidden(true)
                    .matchedTransitionSource(id: transitionPrefix + book.id, in: transition)
                VStack(alignment: .leading, spacing: 2) {
                    Text(BookTitle.compact(book.title)).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                    Text(book.authorOrPlaceholder)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                    if let detail { Text(detail).font(.system(size: 14, weight: .semibold)).padding(.top, 4) }
                    if !note.isEmpty {
                        Text(note).font(.system(size: 14)).foregroundStyle(Color.textBody).lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
                if let shelf = book.placement?.shelf { Badge(text: shelf.shortName) }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 10)
            .bottomSeparator()
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .foregroundStyle(.white)
    }
}
