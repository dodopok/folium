import SwiftUI

struct CollectionsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    let transition: Namespace.ID
    @State private var isNamingCollection = false
    @State private var newName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle("Coleções").padding(.horizontal, 16)
                RaritiesBanner { router.path.append(.rarities) }.padding(.horizontal, 16).padding(.top, 16)
                ForEach(groups, id: \.self) { group in
                    BookGroupRow(group: group, transition: transition).padding(.top, 26)
                }
                newCollectionButton.padding(.horizontal, 16).padding(.top, 28)
            }
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.white)
        .alert("Nova coleção", isPresented: $isNamingCollection) {
            TextField("Nome", text: $newName)
            Button("Cancelar", role: .cancel) {}
            Button("Criar", action: createCollection)
        }
    }

    private var groups: [BookGroup] {
        library.collections.map { .collection(id: $0.id) }
            + (library.anglicanBooks.isEmpty ? [] : [.anglican])
            + library.prominentAuthors.prefix(8).map { .author($0.name) }
    }

    private var newCollectionButton: some View {
        Button {
            newName = ""
            isNamingCollection = true
        } label: {
            HStack(spacing: 8) {
                IconView(.plus, size: 18)
                Text("Nova coleção").font(.system(size: 16, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Color.surface, in: Capsule())
        }
        .buttonStyle(.pressable)
    }

    private func createCollection() {
        guard !newName.trimmed.isEmpty else { return }
        let collection = BookCollection(name: newName.trimmed)
        library.save(collection)
        router.path.append(.group(.collection(id: collection.id)))
    }
}

/// Entry to the rare books, with up to three covers fanned out.
private struct RaritiesBanner: View {
    @Environment(LibraryStore.self) private var library
    let action: () -> Void

    private static let height: CGFloat = 168
    private static let fanCount = 3

    var body: some View {
        let books = library.rareBooks.coversFirst
        Button(action: action) {
            ZStack(alignment: .leading) {
                if let cover = books.first { CoverBackdrop(book: cover, height: Self.height).opacity(0.8) }
                LinearGradient(
                    colors: [.black.opacity(books.isEmpty ? 0 : 0.15), .black.opacity(books.isEmpty ? 0 : 0.6)],
                    startPoint: .leading, endPoint: .init(x: 0.6, y: 0.5))
                if books.isEmpty { emptyContent } else { content(books) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: books.isEmpty ? 118 : Self.height)
            .background(Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.pressable)
    }

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                IconView(.star, size: 20)
                Text("Raridades").font(.system(size: 21, weight: .bold)).tracking(-0.3)
            }
            Text("Marque os livros esgotados, difíceis de achar, com dedicatória ou que foram presentes.")
                .font(.system(size: 15))
                .foregroundStyle(Color(hex: "E4E4E8"))
        }
        .multilineTextAlignment(.leading)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func content(_ books: [Book]) -> some View {
        let fan = Array(books.prefix(Self.fanCount).reversed())
        return HStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                ForEach(Array(fan.enumerated()), id: \.element.id) { index, book in
                    // The last cover, on the right, is the highest one.
                    let slot = CGFloat(index + Self.fanCount - fan.count)
                    BookCover(book: book, width: 86)
                        .shadow(color: .black.opacity(0.5), radius: 10, y: 8)
                        .offset(x: 12 + slot * 44, y: 38 - slot * 9)
                }
            }
            .frame(width: 200, height: Self.height, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 2) {
                Text("Raridades").font(.system(size: 21, weight: .bold)).tracking(-0.3)
                Text(counted(books.count, "livro", "livros"))
                    .font(.system(size: 15))
                    .foregroundStyle(Color(hex: "E4E4E8"))
            }
        }
    }
}

/// Title of a group and a strip with its covers.
private struct BookGroupRow: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    let group: BookGroup
    let transition: Namespace.ID

    private static let maximumCovers = 14

    var body: some View {
        let books = group.books(in: library)
        let name = group.name(in: library)
        VStack(alignment: .leading, spacing: 8) {
            Button {
                router.path.append(.group(group))
            } label: {
                HStack(spacing: 8) {
                    SectionTitle(name)
                    Text("\(books.count)").font(.system(size: 15)).foregroundStyle(Color.textTertiary)
                    Spacer()
                    IconView(.chevron, size: 17).foregroundStyle(Color.textTertiary)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.row)
            .padding(.horizontal, 16)
            if books.isEmpty {
                Text("Nenhum livro ainda")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.textTertiary)
                    .padding(.horizontal, 16)
            } else {
                covers(books.coversFirst.prefix(Self.maximumCovers), transitionPrefix: "group-\(name)-")
            }
        }
    }

    private func covers(_ books: ArraySlice<Book>, transitionPrefix: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) {
                ForEach(books) { book in
                    let transitionID = transitionPrefix + book.id
                    Button {
                        router.openBook(book.id, from: transitionID)
                    } label: {
                        BookCover(book: book, width: 94)
                    }
                    .buttonStyle(.pressable)
                    .matchedTransitionSource(id: transitionID, in: transition)
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 141)
    }
}

/// Back button and title of the pushed screens.
struct PushedHeader: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var detail = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CircleButton(icon: .back, label: "Voltar") { dismiss() }
            HStack(alignment: .firstTextBaseline) {
                ScreenTitle(title).lineLimit(2).minimumScaleFactor(0.8)
                Spacer()
                Text(detail).font(.system(size: 15)).foregroundStyle(Color.textSecondary)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }
}
