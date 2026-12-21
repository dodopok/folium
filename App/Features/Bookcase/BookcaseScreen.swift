import SwiftUI

private struct BookcaseRepresentable: UIViewRepresentable {
    let library: LibraryStore
    let state: BookcaseState
    let revision: Int
    let highlightedIDs: Set<String>?
    let locatedID: String?
    let farBand: ClosedRange<CGFloat>
    let onSelectBook: (String) -> Void
    let onSelectEmptyShelf: (ShelfID) -> Void

    final class Coordinator { var shownRevision = -1 }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> BookcaseView {
        let view = BookcaseView(state: state)
        state.view = view
        return view
    }

    func updateUIView(_ view: BookcaseView, context: Context) {
        view.onSelectBook = onSelectBook
        view.onSelectEmptyShelf = onSelectEmptyShelf
        view.farBand = farBand
        if context.coordinator.shownRevision != revision {
            context.coordinator.shownRevision = revision
            view.show(library.layout, books: library.books)
        }
        view.highlight(highlightedIDs, located: locatedID)
    }
}

/// Home: the whole library as a bookcase.
struct BookcaseScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    let transition: Namespace.ID

    /// Distances of the approved design, from the top of the header and from the bottom of the screen.
    private enum Metrics {
        static let headerInset: CGFloat = 2
        static let bookcaseTop: CGFloat = 146
        static let bookcaseBottom: CGFloat = 250
        static let moduleNames: CGFloat = 245
        static let categories: CGFloat = 208
    }

    var body: some View {
        let state = router.bookcase
        GeometryReader { geometry in
            let top = geometry.safeAreaInsets.top + Metrics.headerInset
            let height = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom
            ZStack(alignment: .topLeading) {
                BookcaseRepresentable(
                    library: library, state: state, revision: library.revision,
                    highlightedIDs: state.highlight.map { Set($0.books(in: library).map(\.id)) },
                    locatedID: state.locatedBookID,
                    farBand: farBand(top: top, height: height),
                    onSelectBook: { router.openBook($0, from: AppRouter.spineTransitionID) },
                    onSelectEmptyShelf: { router.capture = CaptureRequest(mode: .shelf, shelf: $0) }
                )
                transitionSource
                statusBarFade(height: top + 55)
                ZStack(alignment: .topLeading) {
                    LibraryHeader(caption: caption).padding(.top, top)
                    moduleNames.offset(y: height - Metrics.moduleNames)
                    BookcaseCategories().offset(y: height - Metrics.categories)
                }
                .opacity(state.farOpacity)
                .allowsHitTesting(state.farOpacity > 0.5)
                .accessibilityHidden(state.farOpacity < 0.5)
                .opacity(state.opening == .finished ? 1 : 0)
                .offset(y: state.opening == .finished ? 0 : 10)

                BookcaseBottomOverlay()
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 22)
                if state.opening == .title { openingTitle }
            }
            .frame(width: geometry.size.width, height: height)
            .ignoresSafeArea()
        }
        .ignoresSafeArea(.keyboard)
        .task { await router.bookcase.playOpening() }
    }

    private var openingTitle: some View {
        Text("Folium")
            .font(.system(size: 54, weight: .bold))
            .tracking(-1.8)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity.combined(with: .scale(scale: 1.12)))
    }

    private func farBand(top: CGFloat, height: CGFloat) -> ClosedRange<CGFloat> {
        let start = top + Metrics.bookcaseTop
        // The first layout pass measures zero.
        return start...max(start + 1, height - Metrics.bookcaseBottom)
    }

    /// The cover grows out of the spine that was touched.
    private var transitionSource: some View {
        let source = router.bookcase.transitionSource
        return Color.clear
            .frame(width: max(1, source.width), height: max(1, source.height))
            .matchedTransitionSource(id: AppRouter.spineTransitionID, in: transition)
            .offset(x: source.minX, y: source.minY)
            .allowsHitTesting(false)
    }

    private func statusBarFade(height: CGFloat) -> some View {
        LinearGradient(
            stops: [.init(color: .black, location: 0.4), .init(color: .clear, location: 1)],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: height)
        .opacity(router.bookcase.nearOpacity)
        .allowsHitTesting(false)
    }

    private var moduleNames: some View {
        HStack(spacing: 0) {
            ForEach(Bookcase.modules, id: \.self) { Text($0).frame(maxWidth: .infinity) }
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Color.textTertiary)
        .padding(.horizontal, 14)
    }

    private var caption: String {
        if let highlight = router.bookcase.highlight {
            return "\(highlight.label): \(counted(highlight.books(in: library).count, "livro", "livros"))"
        }
        let confirmed = library.confirmedShelves.filter { !$0.isTop }.count
        let books = counted(library.books.count, "livro", "livros")
        return "\(books), \(confirmed) de \(Bookcase.shelves.count) prateleiras conferidas"
    }
}
