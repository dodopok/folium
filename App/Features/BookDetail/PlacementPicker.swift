import SwiftUI

/// Picks a shelf on a map of the bookcase and then the exact spot between two spines.
struct PlacementPicker: View {
    @Environment(LibraryStore.self) private var library
    let book: Book
    /// Photo of a book that is not in the library yet.
    let photo: UIImage?
    /// Receives the shelf and the index among the standing books, or `nil` for the right end.
    let onSave: (ShelfID, Int?) -> Void
    @State private var shelf: ShelfID?
    @State private var index = 0

    init(book: Book, photo: UIImage? = nil, onSave: @escaping (ShelfID, Int?) -> Void) {
        self.book = book
        self.photo = photo
        self.onSave = onSave
        _shelf = State(initialValue: book.placement?.shelf)
    }

    var body: some View {
        SheetScaffold(
            title: "Escolher o lugar", confirmTitle: "Guardar", canConfirm: shelf != nil, onConfirm: save
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        cover
                        VStack(alignment: .leading, spacing: 2) {
                            Text(BookTitle.compact(book.title)).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                            Text(book.authorOrPlaceholder)
                                .font(.system(size: 14))
                                .foregroundStyle(Color.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    ShelfGrid(selection: $shelf, suggestion: library.suggestPlacement(for: book).shelf)
                    if let shelf {
                        position(on: shelf)
                    } else {
                        hint("Toque na prateleira. A sugestão está com contorno.")
                    }
                }
                .padding(18)
            }
        }
        .onChange(of: shelf, initial: true) { if let shelf { index = neighbours(on: shelf).count } }
    }

    @ViewBuilder
    private var cover: some View {
        if let photo {
            Image(uiImage: photo)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 44, height: 44 * CoverRenderer.aspectRatio)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .accessibilityHidden(true)
        } else {
            BookCover(book: book, width: 44).accessibilityHidden(true)
        }
    }

    private func save() {
        guard let shelf else { return }
        let isAtEnd = shelf.isTop || index >= neighbours(on: shelf).count
        onSave(shelf, isAtEnd ? nil : index)
    }

    private func neighbours(on shelf: ShelfID) -> [Book] {
        library.standingBooks(on: shelf, excluding: book.id)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.system(size: 14)).foregroundStyle(Color.textSecondary)
    }

    @ViewBuilder
    private func position(on shelf: ShelfID) -> some View {
        let books = neighbours(on: shelf)
        VStack(alignment: .leading, spacing: 10) {
            Text(shelf.fullName).font(.system(size: 16, weight: .semibold))
            if shelf.isTop {
                hint("Vai para a pilha em cima deste módulo.")
            } else if books.isEmpty {
                hint("Ainda não há livros conferidos aqui. Este será o primeiro.")
            } else {
                // Always two lines, so the row stays still under the finger.
                hint(describeGap(in: books)).lineLimit(2, reservesSpace: true).contentTransition(.opacity)
                GapPicker(books: books, index: $index)
                Text("Deslize sobre as lombadas para escolher o ponto.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.textTertiary)
            }
        }
    }

    private func describeGap(in books: [Book]) -> String {
        if index == 0 { return "O primeiro da esquerda" }
        if index >= books.count { return "O último da direita" }
        return "Entre \(BookTitle.short(books[index - 1].title)) e \(BookTitle.short(books[index].title))"
    }
}

/// Row of spines with a gap that follows the finger.
private struct GapPicker: View {
    let books: [Book]
    @Binding var index: Int

    private static let gapWidth: CGFloat = 26

    var body: some View {
        GeometryReader { geometry in
            let spineWidth = min(24, (geometry.size.width - Self.gapWidth) / CGFloat(books.count))
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(0...books.count, id: \.self) { position in
                    if position == index { gap }
                    if position < books.count {
                        let height = 88 + CGFloat(stableHash(books[position].artSeed, salt: 2) % 20)
                        SpineView(book: books[position], width: spineWidth, height: height).opacity(0.7)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    let target = min(books.count, max(0, Int((drag.location.x / spineWidth).rounded())))
                    guard target != index else { return }
                    Haptics.selection()
                    withAnimation(.quick) { index = target }
                })
        }
        .frame(height: 116)
        .background(Color.shelfNiche)
        .padding(.bottom, 8)
        .background(Color.separatorRaised)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Posição na prateleira")
        .accessibilityValue("\(index + 1) de \(books.count + 1)")
        .accessibilityAdjustableAction { direction in
            index = min(books.count, max(0, index + (direction == .increment ? 1 : -1)))
        }
    }

    private var gap: some View {
        RoundedRectangle(cornerRadius: 3)
            .strokeBorder(.white, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .frame(width: Self.gapWidth - 4, height: 98)
            .padding(.horizontal, 2)
    }
}

/// The bookcase as buttons.
struct ShelfGrid: View {
    @Environment(LibraryStore.self) private var library
    @Binding var selection: ShelfID?
    var suggestion: ShelfID?
    var includesTops = true

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Bookcase.modules, id: \.self) { module in
                VStack(spacing: 6) {
                    if includesTops { cell(ShelfID(module: module, level: 0)) }
                    ForEach(Bookcase.levels, id: \.self) { cell(ShelfID(module: module, level: $0)) }
                }
            }
        }
    }

    private func cell(_ shelf: ShelfID) -> some View {
        let isSelected = selection == shelf
        let isConfirmed = library.shelf(shelf).isConfirmed
        let background: Color = isSelected ? .highlight : isConfirmed ? .track : .field
        return Button {
            Haptics.selection()
            withAnimation(.quick) { selection = shelf }
        } label: {
            VStack(spacing: 1) {
                Text(shelf.shortName).font(.system(size: shelf.isTop ? 13 : 15, weight: .semibold))
                if !shelf.isTop {
                    let count = library.placedBooks(on: shelf).count
                    Text(isConfirmed ? counted(count, "livro", "livros") : "Não conferida")
                        .font(.system(size: 10.5))
                        .foregroundStyle(isSelected ? .black.opacity(0.65) : Color.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(isSelected ? .black : .white)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: shelf.isTop ? 34 : 46)
            .background(background, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if suggestion == shelf, !isSelected {
                    RoundedRectangle(cornerRadius: 9).strokeBorder(.white, lineWidth: 1.5)
                }
            }
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(shelf.fullName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
