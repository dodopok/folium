import SwiftUI

struct RaritiesScreen: View {
    private enum Filter: String, CaseIterable, Identifiable {
        case all, anglican, personal
        var id: String { rawValue }

        var label: String {
            switch self {
            case .all: "Todas"
            case .anglican: "Anglicanas"
            case .personal: "Pessoais"
            }
        }

        func includes(_ book: Book) -> Bool {
            switch self {
            case .all: true
            case .anglican: book.isAnglican
            case .personal: book.rarity?.isPersonal == true
            }
        }
    }

    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    let transition: Namespace.ID
    @State private var filter = Filter.all

    var body: some View {
        let rareBooks = library.rareBooks.coversFirst
        let books = rareBooks.filter(filter.includes)
        VStack(alignment: .leading, spacing: 8) {
            PushedHeader(title: "Raridades", detail: counted(rareBooks.count, "livro", "livros"))
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { option in
                    Chip(title: option.label, isSelected: filter == option) {
                        Haptics.selection()
                        withAnimation(.quick) { filter = option }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if books.isEmpty {
                        EmptyMessage(
                            title: rareBooks.isEmpty ? "Nenhum livro marcado" : "Nenhum livro neste filtro",
                            detail: "Na página do livro, toque em “Marcar como raro” e escolha o motivo.")
                    }
                    ForEach(books) { book in
                        BookRow(
                            book: book, coverWidth: 62, transitionPrefix: "rare", transition: transition,
                            detail: book.rarity?.summary, note: book.rarity?.note ?? ""
                        ) { router.openBook(book.id, from: "rare" + book.id) }
                    }
                    candidatesCard.padding(.top, 16)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 100)
                .animation(.sheet, value: books.map(\.id))
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var candidatesCard: some View {
        let count = BookGroup.anglicanWithoutISBN.books(in: library).count
        if count > 0 {
            Button {
                router.path.append(.group(.anglicanWithoutISBN))
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(counted(count, "anglicano", "anglicanos")) sem ISBN")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Podem ser edições antigas. Vale conferir.")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.textSecondary)
                    }
                    Spacer()
                    IconView(.chevron, size: 17).foregroundStyle(Color.textTertiary)
                }
                .padding(14)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.pressable)
        }
    }
}
