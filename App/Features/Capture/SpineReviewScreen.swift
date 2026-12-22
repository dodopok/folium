import SwiftUI

/// One spine that needs an answer.
struct SpineReviewScreen: View {
    enum Answer {
        case book(Book, cover: UIImage?)
        /// Not a book, or not one to register.
        case ignore
        case later
    }

    let item: ShelfScan.Item
    let image: UIImage?
    let onAnswer: (Answer) -> Void
    @State private var lookup: BookLookupSheet.Scope?

    private var suggestion: Book? {
        switch item.status {
        case .matched(let book), .doubtful(let book): book
        case .unknown: nil
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CircleButton(icon: .back, label: "Voltar") { onAnswer(.later) }
                Text(suggestion == nil ? "Qual é este livro?" : "É este livro?")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.4)
                    .padding(.top, 20)
                    .accessibilityAddTraits(.isHeader)
                photoCard.padding(.top, 16)
                if let suggestion {
                    catalogueCard(suggestion).padding(.top, 10)
                    HStack(spacing: 10) {
                        PillButton(title: "Não", height: 52, prominence: .secondary) { lookup = .everything }
                        PillButton(title: "Sim, é este", height: 52) { onAnswer(.book(suggestion, cover: nil)) }
                    }
                    .padding(.top, 18)
                }
                SectionTitle(suggestion == nil ? "Como identificar" : "Outras formas de identificar")
                    .padding(.top, 32)
                    .padding(.bottom, 2)
                ListRow(icon: .search, title: "Buscar por título, autor ou ISBN") { lookup = .everything }
                ListRow(icon: .plus, title: "Cadastrar como livro novo") { lookup = .newBook }
                ListRow(icon: .close, title: "Não é um livro, ignorar") { onAnswer(.ignore) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .sheet(item: $lookup) { scope in
            BookLookupSheet(scope: scope, suggestion: newBook) { onAnswer(.book($0.book, cover: $0.cover)) }
        }
    }

    private var newBook: Book {
        var book = Book(title: item.readText, author: item.spine.author)
        book.publisher = item.spine.publisher
        return book
    }

    private var photoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.spine.isLyingFlat ? "Na sua foto" : "Na sua foto, girado para leitura")
                .font(.system(size: 14))
                .foregroundStyle(Color.textSecondary)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .accessibilityLabel("Recorte da lombada")
            }
            if !item.readText.isEmpty {
                Text("Lido: \(item.readText)").font(.system(size: 14)).foregroundStyle(Color.textBody).lineLimit(3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func catalogueCard(_ book: Book) -> some View {
        HStack(alignment: .top, spacing: 14) {
            BookCover(book: book, width: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text("No seu catálogo").font(.system(size: 14)).foregroundStyle(Color.textSecondary)
                Text(book.title).font(.system(size: 18, weight: .semibold))
                Text(book.authorOrPlaceholder).font(.system(size: 15)).foregroundStyle(Color.textBody)
                if let shelf = book.placement?.shelf {
                    Text("Hoje registrado \(shelf.locative)").font(.system(size: 14)).foregroundStyle(
                        Color.textSecondary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}
