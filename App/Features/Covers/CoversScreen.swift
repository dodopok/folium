import SwiftUI

struct CoversScreen: View {
    @Environment(LibraryStore.self) private var library
    let transition: Namespace.ID
    @State private var order = BookOrder.recent
    @State private var books: [Book] = []

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                Color.clear.frame(height: 160).id("top")
                CoverGrid(books: books, transitionPrefix: "covers", transition: transition)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 96)
            }
            .scrollIndicators(.hidden)
            .onChange(of: order) { scroll.scrollTo("top", anchor: .top) }
        }
        .overlay(alignment: .top) { header }
        // Runs before the first frame: the grid is never seen empty.
        .onChange(of: library.revision, initial: true) { sort() }
        .onChange(of: order) { withAnimation(.sheet) { sort() } }
    }

    private func sort() { books = order.sorted(library.books, layout: library.layout) }

    private var header: some View {
        VStack(spacing: 6) {
            LibraryHeader(caption: counted(library.books.count, "livro", "livros"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BookOrder.allCases) { option in
                        Chip(title: option.label, isSelected: order == option) {
                            Haptics.selection()
                            order = option
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
        }
        .padding(.top, 2)
        .padding(.bottom, 10)
        .background {
            LinearGradient(
                stops: [.init(color: .black, location: 0.93), .init(color: .clear, location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }
}

/// Three covers per line, wherever books are shown as a grid.
struct CoverGrid: View {
    @Environment(AppRouter.self) private var router
    let books: [Book]
    /// Distinguishes the same book shown on different screens.
    let transitionPrefix: String
    let transition: Namespace.ID

    private static let columns = 3
    private static let spacing: CGFloat = 14
    private static let screenMargins: CGFloat = 32
    @State private var width = UIScreen.main.bounds.width - screenMargins

    var body: some View {
        let coverWidth = (width - Self.spacing * CGFloat(Self.columns - 1)) / CGFloat(Self.columns)
        let columns = Array(repeating: GridItem(.fixed(coverWidth), spacing: Self.spacing), count: Self.columns)
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(books) { book in
                let transitionID = transitionPrefix + book.id
                Button {
                    router.openBook(book.id, from: transitionID)
                } label: {
                    BookCover(book: book, width: coverWidth)
                }
                .buttonStyle(.pressable)
                .matchedTransitionSource(id: transitionID, in: transition)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { if $0 > 0 { width = $0 } }
    }
}
