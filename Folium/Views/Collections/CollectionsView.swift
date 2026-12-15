import SwiftUI
import SwiftData

struct CollectionsView: View {
    @Environment(AppState.self) private var app
    @Query(sort: \Book.title) private var books: [Book]
    @State private var showCleanup = false

    private var rare: [Book] { books.filter(\.isRare) }
    private var reading: [Book] { books.filter { $0.reader != .none } }

    private var topTags: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for book in books {
            for tag in book.tags { counts[tag.lowercased(), default: 0] += 1 }
        }
        return counts.sorted { $0.value > $1.value }.prefix(14).map { (name: $0.key, count: $0.value) }
    }

    private var topAuthors: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for book in books where !book.author.isEmpty { counts[book.author, default: 0] += 1 }
        return counts.filter { $0.value >= 3 }.sorted { $0.value > $1.value }.prefix(8).map { (name: $0.key, count: $0.value) }
    }

    private var messyPublishers: Int { Publishers.groups(books.map(\.publisher)).count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Coleções").font(Theme.title(28)).padding(.top, 12)
                    rarityCard
                    if !reading.isEmpty { readingSection }
                    if !topTags.isEmpty { tagSection }
                    if !topAuthors.isEmpty { authorSection }
                    if messyPublishers > 0 { cleanupCard }
                    if books.isEmpty {
                        ContentUnavailableView(
                            "Nada por aqui ainda",
                            systemImage: "sparkles.rectangle.stack",
                            description: Text("As coleções aparecem quando o acervo chegar.")
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .cozyScreen()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Book.self) { BookDetailView(book: $0) }
            .sheet(isPresented: $showCleanup) { PublisherCleanupView() }
        }
    }

    private var rarityCard: some View {
        NavigationLink {
            RaritiesView()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Theme.amber)
                        .symbolEffect(.pulse)
                    Text("Raridades").font(Theme.title(24)).foregroundStyle(Theme.cream)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                }
                let told = rare.filter { !$0.rarityWhy.isEmpty }.count
                Text(rare.isEmpty
                     ? "O gabinete dos livros que não se acham mais. Marque o primeiro."
                     : "\(rare.count) no gabinete · \(told) com história contada")
                    .font(Theme.text(14))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                if !rare.isEmpty {
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(rare.prefix(12)) { book in
                            SpineView(book: book, height: 78)
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [Color(hex: 0x3A2A16), Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Theme.amber.opacity(0.6), lineWidth: 1.5)
            )
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }

    private var readingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Lendo agora", detail: "\(reading.count)")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(reading) { book in
                        NavigationLink(value: book) {
                            VStack(alignment: .leading, spacing: 6) {
                                BookThumb(book: book, size: 120)
                                Text(book.title)
                                    .font(Theme.text(12, .semibold))
                                    .foregroundStyle(Theme.cream)
                                    .lineLimit(2)
                                    .frame(width: 90, alignment: .leading)
                            }
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
        }
    }

    private var tagSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Por assunto")
            FlowLayout(spacing: 8) {
                ForEach(topTags, id: \.name) { tag in
                    NavigationLink {
                        BookListView(title: tag.name.capitalized, books: books.filter { $0.tags.contains { $0.lowercased() == tag.name } })
                    } label: {
                        Chip(text: "\(tag.name) · \(tag.count)")
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
    }

    private var authorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Autores da casa")
            ForEach(topAuthors, id: \.name) { author in
                NavigationLink {
                    BookListView(title: author.name, books: books.filter { $0.author == author.name })
                } label: {
                    HStack {
                        Text(author.name).font(Theme.text(16, .semibold)).foregroundStyle(Theme.cream).lineLimit(1)
                        Spacer()
                        Text("\(author.count) livros").font(Theme.text(13)).foregroundStyle(Theme.muted)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.muted)
                    }
                    .cozyCard(padding: 14)
                }
                .buttonStyle(PressStyle(scale: 0.98))
            }
        }
    }

    private var cleanupCard: some View {
        Button {
            showCleanup = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars").font(.system(size: 22)).foregroundStyle(Theme.sage)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Arrumar editoras").font(Theme.text(16, .bold)).foregroundStyle(Theme.cream)
                    Text("\(messyPublishers) editoras aparecem com mais de uma grafia.")
                        .font(Theme.text(13))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
            }
            .cozyCard(padding: 14)
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }
}

struct BookListView: View {
    var title: String
    var books: [Book]

    var body: some View {
        List(books) { book in
            NavigationLink(value: book) { BookRow(book: book) }
                .listRowBackground(Theme.panel)
        }
        .listStyle(.insetGrouped)
        .cozyScreen()
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Quebra os filhos em linhas, como palavras num parágrafo.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return arrange(width: width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, point) in result.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + rowHeight))
    }
}
