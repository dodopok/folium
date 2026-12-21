import SwiftUI

/// Cards that light up part of the bookcase, each one showing covers of the books it lights up.
struct BookcaseCategories: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    static let height: CGFloat = 94

    private var state: BookcaseState { router.bookcase }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 10) {
                if state.showsTones {
                    ToneSpines().transition(.opacity.combined(with: .offset(x: 24)))
                } else {
                    cards.transition(.opacity.combined(with: .offset(x: -24)))
                }
            }
            .frame(height: Self.height)
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder
    private var cards: some View {
        CategoryCard(name: "Todos", count: library.books.count, isSelected: state.highlight == nil) {
            state.clearHighlight()
        } art: {
            CoverFan(books: library.books.coversFirst, isOpen: state.highlight == nil)
        }
        CategoryCard(name: "Cores", detail: "Escolher", isSelected: false) {
            withAnimation(.sheet) {
                state.showsTones = true
                state.highlight = .tone(.blue)
            }
        } art: {
            ToneBars()
        }
        ForEach(categories, id: \.highlight) { category in
            let isSelected = state.highlight == category.highlight
            CategoryCard(
                name: category.highlight.shortLabel, count: category.books.count, isSelected: isSelected
            ) {
                state.highlight = isSelected ? nil : category.highlight
            } art: {
                CoverFan(books: category.books.coversFirst, isOpen: isSelected)
            }
        }
    }

    /// Only offers what would light up at least one book.
    private var categories: [(highlight: BookHighlight, books: [Book])] {
        var options: [BookHighlight] = []
        if case .search = state.highlight, let current = state.highlight { options.append(current) }
        options += [.rare, .anglican, .personal]
        options += library.prominentAuthors.prefix(6).map { .author($0.name) }
        return options.map { ($0, $0.books(in: library)) }.filter { !$0.1.isEmpty }
    }
}

private struct CategoryCard<Art: View>: View {
    let name: String
    let detail: String
    let isSelected: Bool
    let action: () -> Void
    let art: Art

    init(
        name: String, detail: String, isSelected: Bool, action: @escaping () -> Void, @ViewBuilder art: () -> Art
    ) {
        self.name = name
        self.detail = detail
        self.isSelected = isSelected
        self.action = action
        self.art = art()
    }

    init(name: String, count: Int, isSelected: Bool, action: @escaping () -> Void, @ViewBuilder art: () -> Art) {
        self.init(
            name: name, detail: counted(count, "livro", "livros"), isSelected: isSelected, action: action, art: art)
    }

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(name)
                        .font(.system(size: 15, weight: .semibold))
                        .tracking(-0.2)
                        .lineSpacing(-1)
                    Spacer(minLength: 0)
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(isSelected ? Color.black.opacity(0.6) : .textTertiary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.vertical, 13)
                art.frame(width: 86, height: BookcaseCategories.height, alignment: .bottom)
            }
            .foregroundStyle(isSelected ? .black : .white)
            .padding(.leading, 15)
            .frame(height: BookcaseCategories.height)
            .background(isSelected ? Color.highlight : .surface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(detail)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .animation(.quick, value: isSelected)
    }
}

/// Three covers held like cards, cut by the bottom of the card. They open when the category is chosen.
private struct CoverFan: View {
    let books: [Book]
    let isOpen: Bool

    var body: some View {
        let covers = Array(books.prefix(3))
        ZStack(alignment: .bottom) {
            // The first cover is in front, so it goes last.
            ForEach(Array(covers.enumerated().reversed()), id: \.element.id) { index, book in
                let slot = CGFloat(index) - CGFloat(covers.count - 1) / 2
                BookCover(book: book, width: 47)
                    .shadow(color: .black.opacity(0.35), radius: 4, x: -1, y: 2)
                    .rotationEffect(.degrees(slot * (isOpen ? 11 : 7)), anchor: .bottom)
                    .offset(x: slot * (isOpen ? 16 : 13), y: (isOpen ? 4 : 13) + abs(slot) * 4)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.sheet, value: isOpen)
    }
}

/// The colours of the library as a small row of books.
private struct ToneBars: View {
    private static let heights: [CGFloat] = [50, 60, 44, 56, 64, 48, 58, 52]

    var body: some View {
        HStack(alignment: .bottom, spacing: 1) {
            ForEach(Array(zip(BookTone.allCases, Self.heights)), id: \.0) { tone, height in
                UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2)
                    .fill(Color(hex: tone.hex))
                    .frame(width: 8, height: height)
            }
        }
        .padding(.trailing, 14)
    }
}

/// One real spine for each colour. The chosen one is pulled up, like a book being taken from the shelf.
private struct ToneSpines: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @State private var examples: [BookTone: Book] = [:]

    private var state: BookcaseState { router.bookcase }

    var body: some View {
        CircleButton(icon: .back, label: "Todas as categorias") {
            withAnimation(.sheet) { state.clearHighlight() }
        }
        .frame(height: BookcaseCategories.height)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(BookTone.allCases) { tone in
                let isSelected = state.highlight == .tone(tone)
                Button {
                    Haptics.selection()
                    state.highlight = .tone(tone)
                } label: {
                    spine(tone)
                        .opacity(isSelected ? 1 : 0.62)
                        .offset(y: isSelected ? -12 : 0)
                        .animation(.sheet, value: isSelected)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(tone.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .task(id: library.revision) { examples = BookTone.examples(in: library.books) }
    }

    private func spine(_ tone: BookTone) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3).fill(Color(hex: tone.hex))
            if let book = examples[tone] {
                SpineView(book: book, width: 34, height: 88).transition(.opacity)
            }
        }
        .frame(width: 34, height: 88)
        .animation(.easeOut(duration: 0.2), value: examples[tone]?.id)
    }
}
