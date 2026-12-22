import SwiftUI

/// "Is this the book?" and the place where it should go.
struct BookProposalScreen: View {
    private enum Sheet: String, Identifiable {
        case lookup, editor, placement
        var id: String { rawValue }
    }

    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @State var proposal: BookProposal
    let onBack: () -> Void
    let onStored: (Book, ShelfID) -> Void
    @State private var sheet: Sheet?

    private var book: Book { proposal.book }
    private var isInPlace: Bool { proposal.match != .new && book.isPlaced }

    var body: some View {
        let suggestion = library.suggestPlacement(for: book)
        ZStack(alignment: .top) {
            CoverBackdrop(book: book, photo: proposal.cover, height: 440).ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                cover.padding(.top, 14)
                details.padding(.top, 20)
                Spacer(minLength: 16)
                if !isInPlace { SuggestedSpot(suggestion: suggestion) }
                actions(suggestion).padding(.top, 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(item: $sheet, content: sheetContent)
        .onAppear { if book.title.isEmpty { sheet = .editor } }
    }

    private static let overlayBackground = Color(hex: "141416").opacity(0.62)

    private var topBar: some View {
        HStack {
            CircleButton(icon: .back, label: "Voltar para a câmera", background: Self.overlayBackground, action: onBack)
            Spacer()
            Button("Não é este") { sheet = .lookup }
                .font(.system(size: 15, weight: .semibold))
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(Self.overlayBackground, in: Capsule())
                .buttonStyle(.pressable)
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var cover: some View {
        if let photo = proposal.cover {
            Image(uiImage: photo)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 170, maxHeight: 236)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(color: .black.opacity(0.6), radius: 25, y: 24)
                .accessibilityLabel("Capa fotografada")
        } else {
            BookCover(book: book, width: 156, usesPhotoProportions: true)
                .shadow(color: .black.opacity(0.6), radius: 25, y: 24)
        }
    }

    private var details: some View {
        VStack(spacing: 3) {
            Text(statusText).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.textSecondary)
            Text(book.title.isEmpty ? "Sem título" : book.title)
                .font(.system(size: 26, weight: .bold))
                .tracking(-0.4)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            Text(book.authorOrPlaceholder).font(.system(size: 16)).foregroundStyle(Color.textBody).lineLimit(2)
            let edition = [book.publisher, book.year].filter { !$0.isEmpty }.joined(separator: ", ")
            if !edition.isEmpty { Text(edition).font(.system(size: 14)).foregroundStyle(Color(hex: "A6A6AF")) }
            if proposal.match == .new {
                Button("Corrigir os dados") { sheet = .editor }
                    .font(.system(size: 15, weight: .semibold))
                    .buttonStyle(.pressable)
                    .frame(minHeight: 40)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var statusText: String {
        switch proposal.match {
        case .new: "Livro novo"
        case .maybeOwned: "Parece ser este, da sua lista"
        case .owned: book.placement.map { "Já está \($0.shelf.locative)" } ?? "Já está na sua lista"
        }
    }

    @ViewBuilder
    private func actions(_ suggestion: PlacementSuggestion) -> some View {
        VStack(spacing: 4) {
            if isInPlace {
                PillButton(title: "Mostrar na estante") {
                    keepCover()
                    router.finishCapture { router.locate(book.id) }
                }
                textButton("Mudar de lugar") { sheet = .placement }
            } else {
                PillButton(title: "Guardar \(suggestion.shelf.locative)") { store(on: suggestion.shelf, at: nil) }
                textButton("Escolher outro lugar") { sheet = .placement }
            }
        }
        .padding(.bottom, 4)
    }

    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 16, weight: .medium))
            .buttonStyle(.pressable)
            .frame(height: 44)
    }

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .lookup:
            BookLookupSheet(suggestion: proposal.match == .new ? book : nil) { found in
                // The photo still shows the right book, whatever was recognized.
                proposal = BookProposal(book: found.book, match: found.match, cover: proposal.cover ?? found.cover)
            }
        case .editor: BookEditor(book: book, title: "Livro novo") { proposal.book = $0 }
        case .placement: PlacementPicker(book: book, photo: proposal.cover) { store(on: $0, at: $1) }
        }
    }

    // MARK: - Saving

    private func store(on shelf: ShelfID, at index: Int?) {
        keepCover()
        library.save(proposal.book)
        library.place(book.id, on: shelf, at: index)
        onStored(book, shelf)
    }

    /// Uses the photo when the book does not have a cover yet.
    private func keepCover() {
        guard let photo = proposal.cover, !book.hasCover, let photoID = library.addPhoto(photo) else { return }
        proposal.book.coverPhotoID = photoID
        proposal.book.spineColors = book.spineColors ?? SpinePalette.colors(from: photo)
        if proposal.match != .new { library.save(proposal.book) }
    }
}

/// Suggested shelf with an empty spot at the end of the row.
private struct SuggestedSpot: View {
    @Environment(LibraryStore.self) private var library
    let suggestion: PlacementSuggestion

    private static let visibleSpines = 11

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Lugar sugerido")
                    Spacer()
                    Text(suggestion.shelf.shortName)
                }
                .font(.system(size: 16, weight: .semibold))
                Text(suggestion.reason).font(.system(size: 14)).foregroundStyle(Color.textSecondary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 12)
            HStack(alignment: .bottom, spacing: 3) {
                SpineRow(items: spines)
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(.white, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .frame(width: 24, height: 98)
            }
            .padding(.trailing, 62)
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .bottomTrailing)
            .clipped()
            .background(Color.shelfNiche)
            .padding(.bottom, 9)
            .background(Color.separatorRaised)
            .accessibilityHidden(true)
        }
        .background(Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var spines: [SpineRow.Item] {
        library.layout[suggestion.shelf].spines.suffix(Self.visibleSpines).compactMap { spine in
            library.book(spine.bookID).map {
                SpineRow.Item(book: $0, width: min(30, spine.width * 1.3), height: spine.height * 0.82)
            }
        }
    }
}
