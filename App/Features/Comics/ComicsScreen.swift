import SwiftUI

struct ComicsScreen: View {
    private enum Section: String, CaseIterable, Identifiable {
        case monicaJovem, classic
        var id: String { rawValue }
        var label: String { self == .monicaJovem ? "Mônica Jovem" : "Antigos" }
    }

    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @State private var section = Section.monicaJovem
    @State private var selectedComic: Comic?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle("Gibis").padding(.horizontal, 16)
                sectionPicker.padding(.horizontal, 16).padding(.top, 14)
                Group {
                    switch section {
                    case .monicaJovem: MonicaJovemCollection(onSelect: open)
                    case .classic: ClassicComics(onSelect: { selectedComic = $0 })
                    }
                }
                .transition(.opacity)
            }
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.white)
        .sheet(item: $selectedComic) { ComicSheet(comic: $0) }
    }

    /// Touching a missing issue opens the camera to add it.
    private func open(issue: Int) {
        if let comic = library.monicaJovemIssues[issue] {
            selectedComic = comic
        } else {
            router.capture = CaptureRequest(mode: .comics)
        }
    }

    private var sectionPicker: some View {
        SegmentedPicker(options: Section.allCases, selection: $section, accessibilityLabel: \.label) {
            option, isSelected in
            Text(option.label)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isSelected ? .black : Color.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
        }
    }
}

/// The hundred issues as spines on five shelves, with the missing ones outlined.
private struct MonicaJovemCollection: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    let onSelect: (Int) -> Void
    @State private var didCopy = false
    /// What is on the shelves now. New issues arrive one by one after the camera closes.
    @State private var shownIssues: Set<Int> = []

    private static let issuesPerShelf = 20

    var body: some View {
        let missing = library.missingMonicaJovemIssues
        VStack(spacing: 0) {
            progress(owned: shownIssues.count).padding(.horizontal, 16).padding(.top, 14)
            VStack(spacing: 8) {
                ForEach(Array(stride(from: 1, through: MonicaJovem.issues.count, by: Self.issuesPerShelf)), id: \.self)
                {
                    first in
                    shelf(issues: first..<(first + Self.issuesPerShelf))
                }
            }
            .padding(.top, 26)
            if !missing.isEmpty {
                PillButton(
                    title: didCopy ? "Lista copiada" : "Copiar a lista das que faltam", height: 48,
                    prominence: .secondary
                ) { copy(missing) }
                .padding(.horizontal, 16)
                .padding(.top, 16)
            }
        }
        .onAppear { shownIssues = Set(library.monicaJovemIssues.keys) }
        .onChange(of: router.capture == nil) { showNewIssues() }
        .onChange(of: library.revision) { showNewIssues() }
    }

    private func showNewIssues() {
        guard router.capture == nil else { return }
        let owned = Set(library.monicaJovemIssues.keys)
        guard owned != shownIssues else { return }
        withAnimation(.sheet.delay(0.35)) { shownIssues = owned }
    }

    private func progress(owned: Int) -> some View {
        let total = MonicaJovem.issues.count
        let missing = total - owned
        return VStack(spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(owned) de \(total)").font(.system(size: 17, weight: .semibold))
                    .contentTransition(.numericText(value: Double(owned)))
                Spacer()
                Text(missing == 0 ? "1ª série completa" : "1ª série, faltam \(missing)")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.textSecondary)
            }
            ProgressBar(value: Double(owned) / Double(total))
        }
        .padding(14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    private func shelf(issues: Range<Int>) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(issues, id: \.self) { issue in
                Button {
                    onSelect(issue)
                } label: {
                    IssueSpine(issue: issue, isOwned: shownIssues.contains(issue))
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 70, alignment: .bottom)
        .padding(.bottom, 6)
        .background(alignment: .bottom) { Color(hex: "232327").frame(height: 6) }
    }

    private func copy(_ missing: [Int]) {
        UIPasteboard.general.string =
            "\(MonicaJovem.series), 1ª série. Faltam: \(missing.map(String.init).joined(separator: ", "))"
        Haptics.success()
        withAnimation(.quick) { didCopy = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.quick) { didCopy = false }
        }
    }
}

private struct IssueSpine: View {
    let issue: Int
    let isOwned: Bool

    var body: some View {
        let look = ComicAppearance(issue: issue)
        Text("\(issue)")
            .font(.system(size: 10.5, weight: .bold))
            .tracking(-0.4)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isOwned ? Color(hex: look.foreground) : Color.textTertiary)
            .padding(.bottom, 5)
            .frame(maxWidth: .infinity)
            .frame(height: isOwned ? 66 : 60, alignment: .bottom)
            .background {
                RoundedRectangle(cornerRadius: 1.5).strokeBorder(Color.separatorRaised, lineWidth: 1)
                // Rises from the shelf when the issue joins the collection.
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(hex: look.background))
                    .scaleEffect(y: isOwned ? 1 : 0, anchor: .bottom)
            }
            .animation(.sheet.delay(Double(issue % 20) * 0.025), value: isOwned)
            .accessibilityLabel(isOwned ? "Edição \(issue)" : "Edição \(issue), falta")
    }
}

private struct ClassicComics: View {
    @Environment(LibraryStore.self) private var library
    let onSelect: (Comic) -> Void

    var body: some View {
        let series = library.classicSeries
        if series.isEmpty {
            EmptyMessage(
                title: "Nenhum gibi antigo ainda",
                detail: "Toque em + e fotografe as capas, uma por uma. O app reconhece a revista e o número.")
        }
        ForEach(series) { item in
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    SectionTitle(item.name)
                    Text("\(item.comics.count)").font(.system(size: 15)).foregroundStyle(Color.textTertiary)
                }
                .padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {
                        ForEach(item.comics) { comic in
                            Button {
                                onSelect(comic)
                            } label: {
                                ComicCover(comic: comic)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 104)
            }
            .padding(.top, 22)
        }
    }
}

/// Details of one comic: remove a copy or replace the photo.
private struct ComicSheet: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    let comic: Comic
    @State private var isReplacingPhoto = false

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                ComicCover(comic: library.comic(comic.id) ?? comic, width: 84)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Edição \(comic.number)").font(.system(size: 18, weight: .semibold))
                    Text(comic.isMonicaJovem ? "\(comic.series), 1ª série" : comic.series)
                        .foregroundStyle(Color.textSecondary)
                    if comic.duplicates > 0 {
                        Text("Mais \(counted(comic.duplicates, "exemplar repetido", "exemplares repetidos"))")
                            .foregroundStyle(Color.textSecondary)
                    }
                }
                .font(.system(size: 16))
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                PillButton(
                    title: comic.duplicates > 0 ? "Remover um" : "Remover", height: 48, prominence: .secondary
                ) {
                    library.removeComicCopy(comic.id)
                    dismiss()
                }
                PillButton(title: comic.coverPhotoID == nil ? "Pôr a foto" : "Trocar a foto", height: 48) {
                    isReplacingPhoto = true
                }
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .presentationDetents([.height(224)])
        .presentationBackground(Color.surface)
        .presentationCornerRadius(26)
        .sheet(isPresented: $isReplacingPhoto) {
            PhotoSourceSheet(title: "Foto da capa") { photo in
                guard var updated = library.comic(comic.id) else { return }
                if let previous = updated.coverPhotoID { library.deletePhoto(previous) }
                updated.coverPhotoID = library.addPhoto(photo, longestSide: 900)
                library.save(updated)
            }
        }
    }
}
