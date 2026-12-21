import SwiftUI

/// What the camera should do when it opens.
struct CaptureRequest: Identifiable, Hashable {
    enum Mode: String, CaseIterable, Identifiable {
        case book, shelf, comics
        var id: String { rawValue }
    }

    var mode: Mode
    /// Shelf being photographed, when it is already known.
    var shelf: ShelfID?

    var id: String { "\(mode.rawValue)-\(shelf?.rawValue ?? "")" }
}

/// Navigation state of the app, and the trips that cross more than one screen.
@MainActor @Observable
final class AppRouter {
    enum Tab { case bookcase, collections, search, comics }

    enum Route: Hashable {
        case book(id: String, transitionID: String)
        case rarities
        case group(BookGroup)
        case household
    }

    struct Toast: Equatable {
        var title: String
        var detail: String
    }

    /// Identifies the spine as the origin of the book page animation.
    static let spineTransitionID = "spine"

    var tab = Tab.bookcase
    var showsCovers = false
    var path: [Route] = []
    var capture: CaptureRequest?
    var searchQuery = ""
    private(set) var toast: Toast?
    let bookcase = BookcaseState()

    @ObservationIgnored private var toastDismissal: Task<Void, Never>?

    var isShowingBookcase: Bool { tab == .bookcase && path.isEmpty && !showsCovers }

    var showsTabBar: Bool {
        if bookcase.opening != .finished { return false }
        if isShowingBookcase, bookcase.locatedBookID != nil { return false }
        switch path.last {
        case nil, .rarities, .group: return true
        case .book, .household: return false
        }
    }

    // MARK: - Moving around

    func select(_ newTab: Tab) {
        if newTab == tab, path.isEmpty {
            guard isShowingBookcase else { return }
            bookcase.clearSelection()
            bookcase.clearHighlight()
            bookcase.view?.showWholeBookcase()
            return
        }
        path = []
        bookcase.clearSelection()
        tab = newTab
        guard newTab == .bookcase else { return }
        showsCovers = false
        bookcase.clearHighlight()
        bookcase.view?.jumpToWholeBookcase()
    }

    func openBook(_ id: String, from transitionID: String) {
        path.append(.book(id: id, transitionID: transitionID))
    }

    private func showBookcase() {
        path = []
        tab = .bookcase
        showsCovers = false
        bookcase.clearSelection()
        bookcase.clearHighlight()
    }

    /// Flies to the spine and fades everything else.
    func locate(_ bookID: String, isRandomPick: Bool = false) {
        let wasOnBookcase = isShowingBookcase
        showBookcase()
        dismissToast()
        bookcase.isRandomPick = isRandomPick
        withAnimation(.sheet) { bookcase.locatedBookID = bookID }
        if !wasOnBookcase { bookcase.view?.jumpToWholeBookcase() }
        Task {
            // Lets the screen that is closing leave before the camera moves.
            if !wasOnBookcase { try? await Task.sleep(for: .milliseconds(260)) }
            bookcase.view?.flyToBook(bookID)
        }
    }

    func locateRandomBook(in library: LibraryStore) {
        let candidates = library.books.filter { $0.id != bookcase.locatedBookID }
        let withCover = candidates.filter(\.hasCover)
        guard let book = (withCover.isEmpty ? candidates : withCover).randomElement() else { return }
        Haptics.light()
        locate(book.id, isRandomPick: true)
    }

    /// Lights up a set of books on the bookcase, seen from afar.
    func highlight(_ highlight: BookHighlight) {
        showBookcase()
        bookcase.highlight = highlight
        if case .tone = highlight { bookcase.showsTones = true }
        bookcase.view?.jumpToWholeBookcase()
    }

    // MARK: - Results of a capture

    /// Closes the camera and lets it leave the screen before `showResult` moves the bookcase.
    func finishCapture(_ showResult: @escaping () -> Void) {
        capture = nil
        Task {
            try? await Task.sleep(for: .milliseconds(420))
            showResult()
        }
    }

    func bookWasPlaced(_ book: Book, on shelf: ShelfID, position: String) {
        showBookcase()
        bookcase.view?.jump(to: shelf)
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            bookcase.view?.dropBook(book.id)
        }
        show(
            Toast(
                title: shelf.isTop ? "Guardado em cima da estante" : "Guardado na \(shelf.rawValue)",
                detail: "\(book.title), \(position.lowercasingFirstLetter)"))
    }

    func shelfWasConfirmed(_ shelf: ShelfID, bookCount: Int) {
        showBookcase()
        bookcase.view?.jump(to: shelf)
        show(
            Toast(
                title: "Prateleira \(shelf.rawValue) conferida",
                detail: "\(counted(bookCount, "livro", "livros")), na ordem da foto"))
    }

    // MARK: - Toast

    func show(_ newToast: Toast, seconds: Double = 5) {
        withAnimation(.sheet) { toast = newToast }
        UIAccessibility.post(notification: .announcement, argument: "\(newToast.title). \(newToast.detail)")
        toastDismissal?.cancel()
        toastDismissal = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { dismissToast() }
        }
    }

    func dismissToast() { withAnimation(.sheet) { toast = nil } }
}
