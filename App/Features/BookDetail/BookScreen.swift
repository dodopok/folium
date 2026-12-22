import SwiftUI

/// Page of one book. Touching a neighbour on the shelf preview switches the page to it.
struct BookScreen: View {
    private enum Sheet: String, Identifiable {
        case editor, placement, cover, spine, dedication, collections
        var id: String { rawValue }
    }

    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.bookIdentifier) private var identifier
    @State private var bookID: String
    @State private var sheet: Sheet?
    @State private var isConfirmingDeletion = false
    @FocusState private var isWritingNote: Bool

    init(bookID: String) { _bookID = State(initialValue: bookID) }

    var body: some View {
        if let book = library.book(bookID) {
            page(book)
        } else {
            Color.black.onAppear { dismiss() }
        }
    }

    private func page(_ book: Book) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                cover(book)
                VStack(alignment: .leading, spacing: 0) { content(book) }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 110)
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .ignoresSafeArea(edges: .top)
        .foregroundStyle(.white)
        .overlay(alignment: .top) { topBar(book) }
        .overlay(alignment: .bottom) {
            mainAction(book)
                .opacity(isWritingNote ? 0 : 1)
                .allowsHitTesting(!isWritingNote)
                .animation(.quick, value: isWritingNote)
        }
        .keyboardDismissButton()
        .sheet(item: $sheet) { sheetContent($0, book: book) }
        .confirmationDialog(
            "Excluir “\(book.title)” da biblioteca?", isPresented: $isConfirmingDeletion, titleVisibility: .visible
        ) {
            Button("Excluir", role: .destructive) {
                dismiss()
                library.delete(book.id)
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("O livro sai dos dois aparelhos.")
        }
    }

    // MARK: - Fixed parts

    private func cover(_ book: Book) -> some View {
        CoverBackdrop(book: book, height: 330)
            .overlay(alignment: .bottom) {
                BookCover(book: book, width: 134, usesPhotoProportions: true)
                    .shadow(color: .black.opacity(0.6), radius: 25, y: 24)
                    .padding(.bottom, 26)
                    .id(book.id)
                    .transition(
                        .asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity), removal: .opacity))
            }
            // Beside the cover, where it can come and go without pushing the title.
            .overlay(alignment: .bottomLeading) {
                if book.isRare { rareBadge.transition(.scale(scale: 0.6, anchor: .leading).combined(with: .opacity)) }
            }
    }

    private var rareBadge: some View {
        HStack(spacing: 5) {
            IconView(.star, size: 13)
            Text("Raro").font(.system(size: 13, weight: .semibold))
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .padding(.vertical, 4)
        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
        .padding(.leading, 16)
        .padding(.bottom, 26)
    }

    private static let overlayBackground = Color(hex: "141416").opacity(0.7)

    private func topBar(_ book: Book) -> some View {
        HStack {
            CircleButton(icon: .back, label: "Voltar", background: Self.overlayBackground) { dismiss() }
            Spacer()
            Menu {
                Button("Editar") { sheet = .editor }
                Button(book.isPlaced ? "Mudar de lugar" : "Escolher o lugar") { sheet = .placement }
                Button("Trocar a foto da capa") { sheet = .cover }
                Button(book.spinePhotoID == nil ? "Fotografar a lombada" : "Trocar a foto da lombada") {
                    sheet = .spine
                }
                if book.spinePhotoID != nil {
                    Button("Usar a lombada desenhada") { library.removeSpinePhoto(of: book.id) }
                }
                Button("Coleções") { sheet = .collections }
                if book.isRare {
                    Button("Tirar das raridades") { withAnimation(.sheet) { update(book) { $0.rarity = nil } } }
                }
                Button("Excluir da biblioteca", role: .destructive) { isConfirmingDeletion = true }
            } label: {
                CircleButtonLabel(icon: .more, iconWeight: 2.8, background: Self.overlayBackground)
            }
            .accessibilityLabel("Mais opções")
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func mainAction(_ book: Book) -> some View {
        PillButton(title: book.isPlaced ? "Mostrar na estante" : "Escolher o lugar") { showPlace(of: book) }
            .padding(.horizontal, 16)
            .padding(.top, 34)
            .background {
                LinearGradient(
                    stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.46)],
                    startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea()
            }
    }

    // MARK: - Content

    @ViewBuilder
    private func content(_ book: Book) -> some View {
        Text(book.title)
            .font(.system(size: 24, weight: .bold))
            .tracking(-0.4)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        Text(book.authorOrPlaceholder).font(.system(size: 16)).foregroundStyle(Color.textSecondary).padding(.top, 5)

        ShelfPreviewCard(book: book, onOpen: { showPlace(of: book) }, onSelectNeighbour: showNeighbour)
            .padding(.top, 16)
        if book.isRare {
            RarityCard(book: book, isWritingNote: $isWritingNote) { sheet = .dedication }
                .id(book.id)
                .padding(.top, 10)
                .transition(.opacity)
        } else {
            // In the same place as the card, which opens from here.
            markAsRareButton(book).padding(.top, 10).transition(.opacity)
        }
        BookFacts(book: book).padding(.top, 10)
        if !book.summary.isEmpty {
            SectionTitle("Sobre o livro").padding(.top, 22).padding(.bottom, 6)
            ExpandableText(text: book.summary).id(book.id)
        }
    }

    private func markAsRareButton(_ book: Book) -> some View {
        Button {
            Haptics.medium()
            withAnimation(.sheet) { update(book) { $0.rarity = Rarity() } }
        } label: {
            HStack(spacing: 10) {
                IconView(.star, size: 19)
                Text("Marcar como raro").font(.system(size: 16, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.pressable)
    }

    @ViewBuilder
    private func sheetContent(_ sheet: Sheet, book: Book) -> some View {
        switch sheet {
        case .editor: BookEditor(book: book, title: "Editar") { library.save($0) }
        case .placement:
            PlacementPicker(book: book) { shelf, index in
                library.place(book.id, on: shelf, at: index)
                Haptics.success()
                router.bookWasPlaced(
                    book, on: shelf, position: library.layout.positionDescription(of: book.id))
            }
        case .cover: PhotoSourceSheet(title: "Foto da capa") { replaceCover(of: book, with: $0) }
        case .spine: PhotoSourceSheet(title: "Foto da lombada") { photographSpine(of: book, in: $0) }
        case .dedication:
            PhotoSourceSheet(title: "Foto da raridade") { photo in
                withAnimation(.sheet) {
                    update(book) { $0.rarity?.photoID = library.addPhoto(photo, longestSide: 1800) }
                }
            }
        case .collections: BookCollectionsSheet(book: book)
        }
    }

    // MARK: - Actions

    private func update(_ book: Book, _ change: (inout Book) -> Void) {
        var updated = library.book(book.id) ?? book
        change(&updated)
        library.save(updated)
    }

    private func replaceCover(of book: Book, with photo: UIImage) {
        if let previous = book.coverPhotoID { library.deletePhoto(previous) }
        update(book) {
            $0.coverPhotoID = library.addPhoto(photo)
            // The colours of the real spine are better than the ones of the cover.
            if $0.spinePhotoID == nil { $0.spineColors = SpinePalette.colors(from: photo) ?? $0.spineColors }
        }
    }

    /// Goes on in the background, so the next book can be photographed meanwhile.
    private func photographSpine(of book: Book, in photo: UIImage) {
        guard let identifier else { return }
        router.show(.init(title: "Lendo a lombada", detail: book.title), seconds: 60)
        Task {
            do {
                let spine = try await identifier.spine(of: book, in: photo)
                let image = await Task.detached { spine.standing(from: photo) }.value
                guard let image, var updated = library.book(book.id) else { throw SpinePhotoFailure.notFound }
                library.setSpinePhoto(image, of: &updated)
                updated.measuredProportion = spine.proportion(in: photo)
                library.save(updated)
                Haptics.success()
                router.show(.init(title: "Lombada atualizada", detail: book.title))
            } catch {
                Haptics.warning()
                let reason = (error as? SpinePhotoFailure) ?? .serverUnavailable
                router.show(.init(title: "A lombada não mudou", detail: reason.message))
            }
        }
    }

    private func showPlace(of book: Book) {
        if book.isPlaced { router.locate(book.id) } else { sheet = .placement }
    }

    private func showNeighbour(_ id: String) {
        guard id != bookID else { return }
        Haptics.selection()
        isWritingNote = false
        withAnimation(.sheet) { bookID = id }
    }
}
