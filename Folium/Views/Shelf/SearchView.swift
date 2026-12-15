import SwiftUI
import SwiftData

enum SearchFilter: String, CaseIterable, Identifiable {
    case all, placed, boxed, rare, reading, noSpine
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Todos"
        case .placed: return "Na estante"
        case .boxed: return "Na caixa"
        case .rare: return "Raros"
        case .reading: return "Lendo"
        case .noSpine: return "Sem foto"
        }
    }

    func accepts(_ book: Book) -> Bool {
        switch self {
        case .all: return true
        case .placed: return book.isPlaced
        case .boxed: return !book.isPlaced
        case .rare: return book.isRare
        case .reading: return book.reader != .none
        case .noSpine: return book.spineImage == nil
        }
    }
}

struct FilterBar: View {
    @Binding var filter: SearchFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchFilter.allCases) { option in
                    Button {
                        withAnimation(.snappy) { filter = option }
                    } label: {
                        Chip(text: option.label, selected: filter == option)
                    }
                    .buttonStyle(PressStyle())
                }
            }
            .padding(.horizontal, 16)
        }
        .sensoryFeedback(.selection, trigger: filter)
    }
}

/// Busca que termina acendendo o livro na estante.
struct SearchView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Book.title) private var books: [Book]
    @State private var query = ""
    @State private var filter: SearchFilter = .all

    private var results: [Book] {
        let needle = TextTools.fold(query.trimmingCharacters(in: .whitespaces))
        return books.filter { filter.accepts($0) && (needle.isEmpty || $0.haystack.contains(needle)) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(results) { book in
                        HStack {
                            NavigationLink(value: book) { BookRow(book: book) }
                            if book.isPlaced {
                                Button {
                                    dismiss()
                                    app.light(book)
                                } label: {
                                    Image(systemName: "lightbulb.fill")
                                        .foregroundStyle(Theme.amber)
                                        .frame(width: 40, height: 40)
                                        .background(Theme.amber.opacity(0.15), in: Circle())
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Acender na estante")
                            }
                        }
                        .listRowBackground(Theme.panel)
                    }
                } header: {
                    Text("\(results.count) livros").font(Theme.text(13)).foregroundStyle(Theme.muted)
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .top) { FilterBar(filter: $filter).padding(.vertical, 8) }
            .cozyScreen()
            .overlay {
                if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Título, autor, editora, ISBN ou tag")
            .navigationTitle("Buscar")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Book.self) { BookDetailView(book: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
            }
        }
    }
}
