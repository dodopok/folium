import SwiftUI

/// What appears at the bottom when the camera is close: the map, the raised book or the located book.
struct BookcaseBottomOverlay: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    private static let tabBarClearance: CGFloat = 78

    var body: some View {
        let state = router.bookcase
        ZStack(alignment: .bottom) {
            if let book = state.locatedBookID.flatMap(library.book) {
                LocatedBookCard(book: book).transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let book = state.browsedBookID.flatMap(library.book) {
                BrowsedBookCard(book: book).aboveTabBar(Self.tabBarClearance).transition(.opacity)
            } else if state.nearOpacity > 0, router.toast == nil {
                BookcaseMap().aboveTabBar(Self.tabBarClearance).opacity(state.nearOpacity)
            }
        }
        .foregroundStyle(.white)
        .animation(.sheet, value: state.locatedBookID)
        .animation(.quick, value: state.browsedBookID == nil)
    }
}

extension View {
    fileprivate func aboveTabBar(_ clearance: CGFloat) -> some View {
        padding(.bottom, clearance).padding(.horizontal, 4)
    }
}

private struct BookcaseMap: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    var body: some View {
        HStack(alignment: .bottom) {
            Button {
                router.bookcase.view?.showWholeBookcase()
            } label: {
                HStack(spacing: 8) {
                    IconView(.expand, size: 18)
                    Text("Ver tudo").font(.system(size: 15, weight: .semibold))
                }
                .padding(.leading, 13)
                .padding(.trailing, 16)
                .frame(height: 44)
                .background(Color.field, in: Capsule())
            }
            .buttonStyle(.pressable)
            Spacer()
            map
        }
        .shadow(color: .black.opacity(0.6), radius: 10, y: 6)
    }

    private var map: some View {
        let window = router.bookcase.mapWindow
        let layout = library.layout
        return ZStack(alignment: .topLeading) {
            MiniBookcase(litShelves: Set(Bookcase.shelves.filter { !layout[$0].isEmpty }), style: .map)
                .offset(x: 5, y: 5)
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(.white, lineWidth: 2)
                .frame(width: window.width, height: window.height)
                .offset(x: window.minX, y: window.minY)
        }
        .frame(width: BookcaseState.mapSize.width, height: BookcaseState.mapSize.height, alignment: .topLeading)
        .background(Color.field)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .gesture(
            DragGesture(minimumDistance: 0).onChanged { drag in
                router.bookcase.view?.moveToMapPoint(drag.location, animated: drag.translation == .zero)
            }
        )
        .accessibilityLabel("Mapa da estante")
    }
}

/// Follows the finger while it slides over the spines.
private struct BrowsedBookCard: View {
    @Environment(LibraryStore.self) private var library
    let book: Book

    var body: some View {
        HStack(spacing: 12) {
            BookCover(book: book, width: 44).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(BookTitle.compact(book.title)).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                Text(book.authorOrPlaceholder)
                    .font(.system(size: 14))
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Badge(text: library.layout.shelf(of: book.id).shortName, background: .track)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(10)
        .frame(height: 86)
        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.6), radius: 15, y: 10)
        .allowsHitTesting(false)
    }
}

/// Tells where the book is, after a search or a random pick.
private struct LocatedBookCard: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    let book: Book

    private var state: BookcaseState { router.bookcase }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                BookCover(book: book, width: 64).accessibilityHidden(true)
                details
                    .contentTransition(.opacity)
                    // Room for a two-line title: the card keeps its height from one book to the next.
                    .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
                    .padding(.trailing, 34)
            }
            HStack(spacing: 10) {
                PillButton(
                    title: state.isRandomPick ? "Sortear outro" : "Buscar outro", height: 48, prominence: .secondary
                ) {
                    if state.isRandomPick { router.locateRandomBook(in: library) } else { router.select(.search) }
                }
                PillButton(title: "Abrir", height: 48) {
                    state.transitionSource = state.view?.screenFrame(of: book.id) ?? .zero
                    router.openBook(book.id, from: AppRouter.spineTransitionID)
                }
            }
        }
        .padding(14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 26))
        .shadow(color: .black.opacity(0.6), radius: 20, y: -8)
        .overlay(alignment: .topTrailing) { closeButton.padding(8) }
    }

    private var details: some View {
        let shelf = library.layout.shelf(of: book.id)
        return VStack(alignment: .leading, spacing: 3) {
            Text(BookTitle.compact(book.title)).font(.system(size: 17, weight: .semibold)).lineLimit(2)
            Text(book.authorOrPlaceholder)
                .font(.system(size: 14))
                .foregroundStyle(Color.textSecondary)
                .lineLimit(1)
            Group {
                if !book.isPlaced {
                    Text("Lugar ainda não conferido")
                } else {
                    Text(shelf.isTop ? "Em cima da estante" : "Prateleira \(shelf.rawValue)")
                }
            }
            .font(.system(size: 14, weight: .semibold))
            .padding(.top, 6)
            Text(book.isPlaced ? library.layout.positionDescription(of: book.id) : "A posição mostrada é provisória")
                .font(.system(size: 14))
                .foregroundStyle(Color.textSecondary)
        }
    }

    private var closeButton: some View {
        Button {
            withAnimation(.sheet) { state.clearSelection() }
            state.view?.showWholeBookcase()
        } label: {
            IconView(.close, size: 15)
                .foregroundStyle(Color.textBody)
                .frame(width: 30, height: 30)
                .background(Color.control, in: Circle())
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("Fechar")
    }
}
