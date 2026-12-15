import SwiftUI
import SwiftData
import PhotosUI

enum AlbumFilter: String, CaseIterable, Identifiable {
    case all, have, missing
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Todas"
        case .have: return "Tenho"
        case .missing: return "Faltam"
        }
    }
}

/// A gibiteca é um álbum de figurinhas: cada edição é um quadradinho a preencher.
struct ComicsView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var app
    @Query(sort: \ComicSeries.createdAt) private var series: [ComicSeries]
    @Query private var issues: [ComicIssue]
    @Query(sort: \Book.title) private var books: [Book]

    @State private var selectedID: UUID?
    @State private var filter: AlbumFilter = .all
    @State private var showNew = false
    @State private var photoFor: Int?
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false

    private var current: ComicSeries? { series.first { $0.uid == selectedID } ?? series.first }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    private var owned: [Int: ComicIssue] {
        guard let current else { return [:] }
        var map: [Int: ComicIssue] = [:]
        for issue in issues where issue.seriesID == current.uid { map[issue.number] = issue }
        return map
    }

    private var otherComics: [Book] { books.filter(\.isComic) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Gibiteca").font(Theme.title(28)).padding(.top, 12)
                    seriesBar
                    if let current {
                        album(current)
                    }
                    if !otherComics.isEmpty { others }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .cozyScreen()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Book.self) { BookDetailView(book: $0) }
            .sheet(isPresented: $showNew) { NewSeriesView { created in selectedID = created.uid } }
            .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, new in attach(new) }
        }
    }

    private var seriesBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(series) { item in
                    Button {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { selectedID = item.uid }
                    } label: {
                        Chip(text: item.name, selected: current?.uid == item.uid)
                    }
                    .buttonStyle(PressStyle())
                }
                Button {
                    showNew = true
                } label: {
                    Chip(text: "Nova coleção", symbol: "plus")
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private func album(_ series: ComicSeries) -> some View {
        let have = owned
        let missing = (1...max(1, series.total)).filter { have[$0] == nil }
        let numbers = (1...max(1, series.total)).filter { number in
            switch filter {
            case .all: return true
            case .have: return have[number] != nil
            case .missing: return have[number] == nil
            }
        }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(have.count)")
                    .font(Theme.title(40, .bold))
                    .contentTransition(.numericText(value: Double(have.count)))
                Text("de \(series.total)").font(Theme.title(20))
                Spacer()
                ShareLink(item: huntList(series, missing)) {
                    Label("Lista de caça", systemImage: "square.and.arrow.up")
                        .font(Theme.text(14, .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Theme.albumInk, in: Capsule())
                        .foregroundStyle(Theme.album)
                }
            }
            ProgressView(value: Double(have.count), total: Double(max(1, series.total)))
                .tint(Theme.clay)
                .animation(.spring(response: 0.5, dampingFraction: 0.7), value: have.count)

            Picker("Filtro", selection: $filter.animation(.snappy)) {
                ForEach(AlbumFilter.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(numbers, id: \.self) { number in
                    StickerCell(number: number, issue: have[number]) {
                        toggle(series, number, have[number])
                    } onPhoto: {
                        photoFor = number
                        showPhotoPicker = true
                    }
                }
            }
            Text("Toque para colar ou descolar. Segure para pôr a foto da capa.")
                .font(Theme.text(12))
                .foregroundStyle(Theme.albumInk.opacity(0.7))
        }
        .padding(16)
        .foregroundStyle(Theme.albumInk)
        .background(Theme.album, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .environment(\.colorScheme, .light)
        .sensoryFeedback(.impact(weight: .medium), trigger: have.count)
    }

    private var others: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Outros gibis do acervo", detail: "\(otherComics.count)")
            ForEach(otherComics) { book in
                NavigationLink(value: book) { BookRow(book: book).cozyCard(padding: 12) }
                    .buttonStyle(PressStyle(scale: 0.98))
            }
        }
    }

    private func huntList(_ series: ComicSeries, _ missing: [Int]) -> String {
        if missing.isEmpty { return "\(series.name): coleção completa!" }
        return "\(series.name)\nFaltam \(missing.count): " + missing.map(String.init).joined(separator: ", ")
    }

    private func toggle(_ series: ComicSeries, _ number: Int, _ issue: ComicIssue?) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
            if let issue {
                ctx.delete(issue)
            } else {
                ctx.insert(ComicIssue(seriesID: series.uid, number: number))
            }
        }
        if issue == nil {
            Game.award(.comic, "Edição \(number) no álbum", ctx: ctx, app: app)
        }
    }

    private func attach(_ item: PhotosPickerItem?) {
        guard let item, let number = photoFor, let current else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                let existing = issues.first { $0.seriesID == current.uid && $0.number == number }
                let issue = existing ?? ComicIssue(seriesID: current.uid, number: number)
                if existing == nil {
                    ctx.insert(issue)
                    Game.award(.comic, "Edição \(number) no álbum", ctx: ctx, app: app)
                }
                issue.coverImage = image.coverData()
            }
            photoItem = nil
            photoFor = nil
        }
    }
}

struct StickerCell: View {
    var number: Int
    var issue: ComicIssue?
    var onTap: () -> Void
    var onPhoto: () -> Void

    private var has: Bool { issue != nil }

    var body: some View {
        Button(action: onTap) {
            ZStack {
                if let issue {
                    if let cover = ImageCache.shared.image("comic-\(issue.uid)", data: issue.coverImage) {
                        Image(uiImage: cover).resizable().scaledToFill()
                    } else {
                        LinearGradient(colors: [Theme.clay, Color(hex: 0xC8553D)], startPoint: .top, endPoint: .bottom)
                        Text("\(number)").font(Theme.title(20, .bold)).foregroundStyle(.white)
                    }
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Theme.albumInk.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    Text("\(number)").font(Theme.text(15, .bold)).foregroundStyle(Theme.albumInk.opacity(0.45))
                }
            }
            .aspectRatio(0.72, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .bottomTrailing) {
                if has, issue?.coverImage != nil {
                    Text("\(number)")
                        .font(Theme.text(10, .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.6), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(3)
                }
            }
            .rotation3DEffect(.degrees(has ? 0 : 360), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
            .scaleEffect(has ? 1 : 0.96)
            .shadow(color: .black.opacity(has ? 0.25 : 0), radius: 3, y: 2)
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .contextMenu {
            Button("Foto da capa", systemImage: "photo") { onPhoto() }
            Button(has ? "Descolar" : "Colar", systemImage: has ? "minus.circle" : "plus.circle") { onTap() }
        }
        .accessibilityLabel("Edição \(number), \(has ? "tenho" : "falta")")
    }
}

struct NewSeriesView: View {
    var onCreate: (ComicSeries) -> Void

    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var total = 50

    var body: some View {
        NavigationStack {
            Form {
                Section("Coleção") {
                    TextField("Nome", text: $name)
                    Stepper("Edições: \(total)", value: $total, in: 1...999)
                }
                .listRowBackground(Theme.panel)
            }
            .cozyScreen()
            .navigationTitle("Nova coleção")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Criar") {
                        let created = ComicSeries(name: name.trimmingCharacters(in: .whitespaces), total: total)
                        ctx.insert(created)
                        onCreate(created)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
