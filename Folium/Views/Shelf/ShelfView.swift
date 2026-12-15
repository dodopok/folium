import SwiftUI
import SwiftData
import TipKit

struct ScanTip: Tip {
    var title: Text { Text("Comece pela caixa") }
    var message: Text? {
        Text("Traga o acervo do Libib em Jornada, Ajustes. Depois dê um lugar a cada livro ou fotografe uma prateleira inteira.")
    }
    var image: Image? { Image(systemName: "shippingbox.fill") }
}

struct ShelfView: View {
    @Environment(AppState.self) private var app
    @Query(sort: \Book.position) private var books: [Book]
    @Query private var houses: [Household]
    @Namespace private var zoom
    @State private var path = NavigationPath()
    @State private var module = 0
    @State private var showSearch = false
    @State private var showBox = false
    @State private var checking: ShelfRef?
    @State private var decorating: ShelfRef?

    private var house: Household? { houses.first }
    private var moduleCount: Int { max(1, house?.moduleCount ?? 4) }
    private var shelfCount: Int { max(1, house?.shelfCount ?? 5) }
    private var boxed: Int { books.filter { !$0.isPlaced }.count }
    private var placed: Int { books.count - boxed }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        header
                        searchBar
                        if books.isEmpty { TipView(ScanTip()).tipBackground(Theme.panel) }
                        if boxed > 0 { boxBanner }
                        modulePicker
                        bookcase
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .onChange(of: app.highlight) { _, new in focus(new, proxy) }
            }
            .cozyScreen()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Book.self) { book in
                BookDetailView(book: book)
                    .navigationTransition(.zoom(sourceID: book.uid, in: zoom))
            }
            .sheet(isPresented: $showSearch) { SearchView() }
            .sheet(isPresented: $showBox) { BoxView() }
            .sheet(item: $checking) { ref in ShelfCheckView(ref: ref) }
            .sheet(item: $decorating) { ref in DecorPickerView(ref: ref) }
            .task(id: app.highlight) {
                guard app.highlight != nil else { return }
                try? await Task.sleep(for: .seconds(6))
                if !Task.isCancelled { app.highlight = nil }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(house?.name ?? "Nossa biblioteca")
                    .font(Theme.title(28))
                Text("\(placed) na estante · \(boxed) na caixa")
                    .font(Theme.text(14))
                    .foregroundStyle(Theme.muted)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: placed)
            }
            Spacer()
            LeafChip(leaves: house?.leaves ?? 0)
        }
        .padding(.top, 12)
    }

    private var searchBar: some View {
        Button {
            showSearch = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                Text("Onde está aquele livro?")
                Spacer()
            }
            .font(Theme.text(16))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(Theme.panel, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }

    private var boxBanner: some View {
        Button {
            showBox = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.clay)
                    .symbolEffect(.wiggle, value: boxed)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Caixa do Libib").font(Theme.text(16, .bold))
                    Text("\(boxed) livros esperando um lugar")
                        .font(Theme.text(13))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
            }
            .cozyCard(padding: 14)
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }

    private var modulePicker: some View {
        HStack(spacing: 8) {
            ForEach(0..<moduleCount, id: \.self) { index in
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { module = index }
                } label: {
                    Chip(text: "Estante \(Shelving.letter(index))", selected: module == index)
                }
                .buttonStyle(PressStyle())
            }
            Spacer(minLength: 0)
        }
        .sensoryFeedback(.selection, trigger: module)
    }

    private var bookcase: some View {
        let current = min(module, moduleCount - 1)
        return VStack(spacing: 0) {
            ForEach(0...shelfCount, id: \.self) { shelf in
                let ref = ShelfRef(module: current, shelf: shelf)
                ShelfRow(
                    ref: ref,
                    books: Shelving.books(books, in: ref),
                    decor: Decor.find(house?.decor[ref.id]),
                    highlight: app.highlight,
                    zoom: zoom,
                    onCheck: { checking = ref },
                    onDecor: { decorating = ref }
                )
                .id(ref.id)
            }
        }
        .padding(.vertical, 8)
        .background(Theme.wood, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 2)
        )
        .id(current)
        .transition(.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        ))
    }

    /// Leva a estante até o livro que deve acender.
    private func focus(_ id: UUID?, _ proxy: ScrollViewProxy) {
        guard let id, let book = books.first(where: { $0.uid == id }), book.isPlaced else { return }
        path = NavigationPath()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            module = min(book.module, moduleCount - 1)
        }
        let target = ShelfRef(module: book.module, shelf: book.shelf).id
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo(target, anchor: .center) }
        }
    }
}

struct ShelfRow: View {
    var ref: ShelfRef
    var books: [Book]
    var decor: Decor?
    var highlight: UUID?
    var zoom: Namespace.ID
    var onCheck: () -> Void
    var onDecor: () -> Void

    private var standing: [Book] { books.filter { !$0.lying } }
    private var lying: [Book] { books.filter(\.lying) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            label
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .bottom, spacing: 2) {
                        if books.isEmpty { emptyHint }
                        ForEach(standing) { book in
                            spine(book)
                        }
                        if !lying.isEmpty { pile }
                        decorSlot
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: ref.shelf == 0 ? 96 : 150, alignment: .bottom)
                }
                .task(id: highlight) {
                    guard let highlight, books.contains(where: { $0.uid == highlight }) else { return }
                    try? await Task.sleep(for: .milliseconds(700))
                    withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo(highlight, anchor: .center) }
                }
            }
            plank
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            Text(Shelving.shelfName(ref.shelf))
                .font(Theme.text(12, .bold))
                .foregroundStyle(Theme.muted)
            Text("\(books.count)")
                .font(Theme.text(12, .semibold))
                .foregroundStyle(Theme.muted.opacity(0.6))
            Spacer()
            Menu {
                Button("Conferir esta prateleira", systemImage: "checkmark.seal") { onCheck() }
                Button("Decorar", systemImage: "sparkles") { onDecor() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 36, height: 26)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private func spine(_ book: Book) -> some View {
        NavigationLink(value: book) {
            SpineView(book: book, height: ref.shelf == 0 ? 84 : 132, lit: highlight == book.uid)
                .matchedTransitionSource(id: book.uid, in: zoom)
        }
        .buttonStyle(PressStyle(scale: 0.93))
        .id(book.uid)
        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.55)
                .scaleEffect(y: phase.isIdentity ? 1 : 0.94, anchor: .bottom)
        }
    }

    /// Livros deitados sobre a fileira.
    private var pile: some View {
        VStack(spacing: 2) {
            ForEach(lying.reversed()) { book in
                NavigationLink(value: book) {
                    Text(book.title)
                        .font(.system(size: 10, weight: .semibold, design: .serif))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .frame(width: 118, height: max(14, book.spineWidth * 0.62))
                        .background(book.spineColor, in: RoundedRectangle(cornerRadius: 3))
                        .overlay {
                            if highlight == book.uid {
                                RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.amber, lineWidth: 3)
                            }
                        }
                        .matchedTransitionSource(id: book.uid, in: zoom)
                }
                .buttonStyle(PressStyle())
                .id(book.uid)
            }
        }
        .padding(.leading, 8)
    }

    private var decorSlot: some View {
        Button(action: onDecor) {
            if let decor {
                Text(decor.emoji)
                    .font(.system(size: 38))
                    .phaseAnimator([0.0, 1.0]) { view, phase in
                        view.rotationEffect(.degrees(phase * 4 - 2), anchor: .bottom)
                    } animation: { _ in
                        .easeInOut(duration: 2.4)
                    }
            } else {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.muted.opacity(0.6))
                    .frame(width: 38, height: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    )
            }
        }
        .buttonStyle(PressStyle(scale: 0.85))
        .padding(.leading, 12)
        .accessibilityLabel(decor.map { "Enfeite: \($0.name)" } ?? "Decorar a prateleira")
    }

    private var emptyHint: some View {
        Text("Prateleira vazia")
            .font(Theme.text(13))
            .foregroundStyle(Theme.muted.opacity(0.6))
            .padding(.bottom, 16)
            .padding(.trailing, 8)
    }

    private var plank: some View {
        LinearGradient(colors: [Color(hex: 0x2A211B), Color(hex: 0x0D0907)], startPoint: .top, endPoint: .bottom)
            .frame(height: 9)
            .shadow(color: .black.opacity(0.6), radius: 4, y: 3)
    }
}
