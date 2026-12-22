import SwiftUI

/// Photo of the shelf with a mark on every spine, and the doubts one by one.
struct ShelfReviewScreen: View {
    @State var scan: ShelfScan
    /// Back to the camera, to photograph the shelf again.
    let onBack: () -> Void
    /// The second value tells whether the books that did not show up in the photo stay on the shelf.
    let onConfirm: (ShelfScan, Bool) -> Void
    @Environment(LibraryStore.self) private var library
    @State private var reviewedItem: ShelfScan.Item?
    @State private var missingBooks: [Book] = []
    @State private var isAskingAboutMissing = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 12)
            ShelfPhoto(scan: scan) { reviewedItem = $0 }
            Spacer(minLength: 12)
            panel
        }
        .background(Color.black.ignoresSafeArea())
        .alert(missingTitle, isPresented: $isAskingAboutMissing) {
            Button("Manter na \(scan.shelf.rawValue)") { onConfirm(scan, true) }
            Button("Tirar da \(scan.shelf.rawValue)", role: .destructive) { onConfirm(scan, false) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(missingDetail)
        }
        .accessibilityHidden(reviewedItem != nil)
        .overlay {
            // One doubt slides out as the next one slides in.
            ZStack {
                if let item = reviewedItem {
                    SpineReviewScreen(
                        item: item, image: scan.image(of: item),
                        onAnswer: { answer in apply(answer, to: item) }
                    )
                    .id(item.id)
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
                }
            }
            .animation(.sheet, value: reviewedItem?.id)
        }
    }

    private var header: some View {
        ZStack {
            VStack(spacing: 0) {
                Text("Prateleira \(scan.shelf.rawValue)").font(.system(size: 17, weight: .semibold))
                Text(counted(scan.items.count, "lombada encontrada", "lombadas encontradas"))
                    .font(.system(size: 14))
                    .foregroundStyle(Color.textBody)
            }
            HStack {
                CircleButton(icon: .close, label: "Voltar para a câmera", iconSize: 18, action: onBack)
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(scan.matchedCount) de \(scan.items.count) reconhecidos").font(.system(size: 18, weight: .semibold))
                .contentTransition(.numericText(value: Double(scan.matchedCount)))
            Text(panelDetail).font(.system(size: 16)).foregroundStyle(Color.textSecondary)
                .lineLimit(2, reservesSpace: true)
                .contentTransition(.opacity)
                .padding(.top, 3)
            // Always two buttons: the photo above keeps its place until the end.
            VStack(spacing: 10) {
                if let next = scan.firstToReview {
                    PillButton(title: "Conferir \(counted(scan.reviewCount, "livro", "livros"))", height: 52) {
                        reviewedItem = next
                    }
                    if scan.matchedCount > 0 {
                        PillButton(title: "Guardar só os reconhecidos", height: 52, prominence: .secondary) {
                            confirm()
                        }
                    } else {
                        photographAgainButton
                    }
                } else {
                    PillButton(title: "Guardar na \(scan.shelf.rawValue)", height: 52) { confirm() }
                    photographAgainButton
                }
            }
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 26))
        .padding(.horizontal, 12)
        .animation(.sheet, value: scan.reviewCount)
    }

    private var photographAgainButton: some View {
        PillButton(title: "Fotografar de novo", height: 52, prominence: .secondary, action: onBack)
    }

    /// Fewer spines than this usually means that the photo was taken from too far.
    private static let fewSpines = 5

    private var panelDetail: String {
        if scan.items.count < Self.fewSpines {
            return "Poucas lombadas deram para ler. Para achar mais, chegue perto e enquadre só esta prateleira."
        }
        if scan.isApproximate {
            return "Foto lida sem o Claude, com menos precisão. Toque em uma lombada para corrigir."
        }
        return scan.reviewCount == 0
            ? "A ordem da foto vira a ordem da estante."
            : "Toque em uma lombada para corrigir ou trocar o livro."
    }

    // MARK: - Saving

    /// Asks first when books registered on this shelf did not show up in the photo.
    private func confirm() {
        missingBooks = library.booksMissing(from: scan.readings, on: scan.shelf)
        if missingBooks.isEmpty { onConfirm(scan, true) } else { isAskingAboutMissing = true }
    }

    private var missingTitle: String {
        let verb = missingBooks.count == 1 ? "apareceu" : "apareceram"
        return "\(counted(missingBooks.count, "livro", "livros")) da \(scan.shelf.rawValue) não \(verb) na foto"
    }

    private static let namedBooks = 3

    private var missingDetail: String {
        let names = missingBooks.prefix(Self.namedBooks).map { BookTitle.short($0.title) }.joined(separator: ", ")
        let others = missingBooks.count - Self.namedBooks
        return others > 0 ? "\(names) e mais \(others)." : "\(names)."
    }

    private func apply(_ answer: SpineReviewScreen.Answer, to item: ShelfScan.Item) {
        switch answer {
        case .book(let book, let cover): scan.confirm(book, cover: cover, for: item.id)
        case .ignore: scan.remove(item.id)
        case .later:
            reviewedItem = nil
            return
        }
        Haptics.selection()
        // Goes straight to the next doubt, unless the user was fixing one that was already settled.
        reviewedItem = item.needsReview ? scan.firstToReview : nil
    }
}

/// The part of the photo that has the books, scrolling sideways when the shelf is long.
private struct ShelfPhoto: View {
    let scan: ShelfScan
    let onSelect: (ShelfScan.Item) -> Void

    private static let margin: CGFloat = 0.03
    private static let maximumHeight: CGFloat = 400
    private static let minimumSpineWidth: CGFloat = 15

    /// Region that contains every spine, from 0 to 1.
    private var region: CGRect {
        let boxes = scan.items.map(\.spine.box)
        guard let first = boxes.first else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return boxes.dropFirst().reduce(first) { $0.union($1) }
            .insetBy(dx: -Self.margin, dy: -Self.margin)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    var body: some View {
        GeometryReader { geometry in
            let region = region
            let photoSize = scan.photo.pixelSize
            let aspectRatio = region.width * photoSize.width / (region.height * photoSize.height)
            let comfortableWidth = CGFloat(scan.items.count) * Self.minimumSpineWidth
            let height = min(
                Self.maximumHeight, geometry.size.height,
                max(geometry.size.width, comfortableWidth) / aspectRatio)
            let width = height * aspectRatio
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    Image(uiImage: scan.photo)
                        .resizable()
                        .frame(width: width / region.width, height: height / region.height)
                        .offset(
                            x: -region.minX * width / region.width, y: -region.minY * height / region.height
                        )
                        .frame(width: width, height: height, alignment: .topLeading)
                        .clipped()
                        .accessibilityHidden(true)
                    ForEach(scan.items) { item in
                        let box = item.spine.box
                        SpineMark(item: item) { onSelect(item) }
                            .frame(width: box.width / region.width * width, height: box.height / region.height * height)
                            .offset(
                                x: (box.minX - region.minX) / region.width * width,
                                y: (box.minY - region.minY) / region.height * height)
                    }
                }
                .frame(width: width, height: height, alignment: .topLeading)
                .padding(.bottom, 14)
                .frame(minWidth: geometry.size.width)
            }
            .frame(maxHeight: .infinity)
        }
    }
}

private struct SpineMark: View {
    let item: ShelfScan.Item
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(color, style: StrokeStyle(lineWidth: 2, dash: item.needsReview ? [5, 3] : []))
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    Group {
                        if item.needsReview {
                            Text("?").font(.system(size: 12, weight: .bold))
                        } else {
                            IconView(.check, size: 11, weight: 3.4)
                        }
                    }
                    .foregroundStyle(.black)
                    .frame(width: 18, height: 18)
                    .background(color, in: Circle())
                    .offset(y: 10)
                }
        }
        .buttonStyle(.row)
        .accessibilityLabel(label)
    }

    private var color: Color {
        switch item.status {
        case .matched: .detected
        case .doubtful: .warning
        case .unknown: .white
        }
    }

    private var label: String {
        switch item.status {
        case .matched(let book): book.title
        case .doubtful(let book): "\(book.title), falta confirmar"
        case .unknown: "Lombada não reconhecida"
        }
    }
}
