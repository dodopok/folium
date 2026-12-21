import SwiftUI

/// Shelf of the book, with its neighbours when the spot is confirmed.
struct ShelfPreviewCard: View {
    @Environment(LibraryStore.self) private var library
    let book: Book
    let onOpen: () -> Void
    let onSelectNeighbour: (String) -> Void
    @State private var width = UIScreen.main.bounds.width - 32

    private static let maximumSpines = 13

    var body: some View {
        let shelf = book.placement?.shelf
        let items = neighbours
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(shelf?.fullName ?? "Lugar ainda não conferido")
                    Spacer()
                    if let shelf, !shelf.isTop { Text(shelf.shortName) }
                }
                .font(.system(size: 16, weight: .semibold))
                Text(
                    shelf == nil
                        ? "Fotografe a prateleira ou escolha o lugar"
                        : library.layout.positionDescription(of: book.id)
                )
                .font(.system(size: 14))
                .foregroundStyle(Color.textSecondary)
                .padding(.top, 2)
                .padding(.bottom, 14)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.pressable)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !items.isEmpty {
                SpineRow(items: items, highlightedID: book.id, onSelect: onSelectNeighbour)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 116, alignment: .bottomLeading)
                    .background(Color.shelfNiche)
                    .padding(.bottom, 9)
                    .background(Color.separatorRaised)
            }
        }
        .background(Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }

    /// A window of the shelf around the book, scaled to fill the card.
    private var neighbours: [SpineRow.Item] {
        guard let shelf = book.placement?.shelf else { return [] }
        let spines = library.layout[shelf].spines
        guard let position = spines.firstIndex(where: { $0.bookID == book.id }) else { return [] }
        let start = max(0, min(position - 5, spines.count - Self.maximumSpines))
        let window = spines[start..<min(spines.count, start + Self.maximumSpines)]
        let scale = (width - 28) / max(1, window.reduce(0) { $0 + $1.width })
        return window.compactMap { spine in
            library.book(spine.bookID).map {
                SpineRow.Item(book: $0, width: min(44, spine.width * scale), height: spine.height * 0.86)
            }
        }
    }
}

/// Reasons, note and dedication photo of a rare book.
struct RarityCard: View {
    @Environment(LibraryStore.self) private var library
    let book: Book
    let isWritingNote: FocusState<Bool>.Binding
    let onPhotographDedication: () -> Void
    @State private var note = ""

    var body: some View {
        let rarity = book.rarity ?? Rarity()
        VStack(alignment: .leading, spacing: 12) {
            Text("Por que é raro").font(.system(size: 16, weight: .semibold))
            FlowLayout {
                ForEach(Rarity.Reason.allCases) { reason in
                    Chip(title: reason.label, isSelected: rarity.reasons.contains(reason), background: .field) {
                        Haptics.selection()
                        withAnimation(.quick) { update { $0.toggle(reason) } }
                    }
                }
            }
            noteField(isPersonal: rarity.isPersonal)
            if let photo = rarity.photoID.flatMap({ library.photos.image($0, pixels: 1100) }) {
                Image(uiImage: photo)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("Foto da dedicatória")
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            photoButton(isPersonal: rarity.isPersonal, hasPhoto: rarity.photoID != nil)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
        .onAppear { note = rarity.note }
        .onDisappear(perform: saveNote)
        .onChange(of: isWritingNote.wrappedValue) { if !isWritingNote.wrappedValue { saveNote() } }
    }

    private func noteField(isPersonal: Bool) -> some View {
        let prompt =
            isPersonal
            ? "De quem veio, quando, e o que está escrito" : "Onde achou, quanto custou, por que é difícil"
        return TextField("", text: $note, prompt: Text(prompt).foregroundStyle(Color.textTertiary), axis: .vertical)
            .font(.system(size: 16))
            .lineLimit(3...8)
            .focused(isWritingNote)
            .padding(12)
            .background(Color.field, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel("Anotação sobre a raridade")
    }

    private func photoButton(isPersonal: Bool, hasPhoto: Bool) -> some View {
        let subject = isPersonal ? "a dedicatória" : "um detalhe"
        return Button(action: onPhotographDedication) {
            HStack(spacing: 8) {
                IconView(.camera, size: 18)
                Text(hasPhoto ? "Trocar a foto" : "Fotografar \(subject)").contentTransition(.opacity)
            }
            .font(.system(size: 15, weight: .semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Color.field, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.pressable)
    }

    private func saveNote() {
        let trimmed = note.trimmed
        guard let current = library.book(book.id)?.rarity, current.note != trimmed else { return }
        update { $0.note = trimmed }
    }

    private func update(_ change: (inout Rarity) -> Void) {
        guard var updated = library.book(book.id), var rarity = updated.rarity else { return }
        change(&rarity)
        updated.rarity = rarity
        library.save(updated)
    }
}

struct BookFacts: View {
    let book: Book

    var body: some View {
        HStack(spacing: 8) {
            fact("Editora", book.publisher)
            fact("Ano", book.year)
            fact("Páginas", book.pages)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func fact(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value.isEmpty ? "Sem dado" : value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(value.isEmpty ? Color.textTertiary : .white)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Text(name).font(.system(size: 13)).foregroundStyle(Color(hex: "A6A6AF"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(12)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

struct ExpandableText: View {
    let text: String
    @State private var isExpanded = false

    private static let longTextLength = 340

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.system(size: 15))
                .lineSpacing(4)
                .foregroundStyle(Color.textBody)
                .lineLimit(isExpanded ? nil : 7)
            if text.count > Self.longTextLength {
                Button(isExpanded ? "Mostrar menos" : "Ler tudo") { withAnimation(.sheet) { isExpanded.toggle() } }
                    .font(.system(size: 15, weight: .semibold))
                    .buttonStyle(.row)
                    .frame(minHeight: 36)
            }
        }
    }
}
