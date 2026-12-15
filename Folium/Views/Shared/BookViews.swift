import SwiftUI

/// Uma lombada na estante: foto, capa de frente ou lombada tipográfica.
struct SpineView: View {
    var book: Book
    var height: CGFloat = 132
    var lit = false

    private var tall: CGFloat { height * book.scale * book.heightJitter }

    var body: some View {
        content
            .overlay {
                if lit {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Theme.amber, lineWidth: 3)
                        .phaseAnimator([0.35, 1.0]) { view, phase in
                            view.opacity(phase)
                        } animation: { _ in
                            .easeInOut(duration: 0.7)
                        }
                }
            }
            .shadow(color: lit ? Theme.amber.opacity(0.9) : .black.opacity(0.35), radius: lit ? 16 : 2, x: lit ? 0 : 1, y: 0)
            .offset(y: lit ? -12 : 0)
            .animation(.spring(response: 0.5, dampingFraction: 0.55), value: lit)
            .accessibilityLabel("\(book.title), \(book.author)")
    }

    @ViewBuilder
    private var content: some View {
        if book.display == .photo, let image = ImageCache.shared.image("spine-\(book.uid)", data: book.spineImage) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(height: tall)
                .clipShape(RoundedRectangle(cornerRadius: 2))
        } else if book.display == .cover, let image = ImageCache.shared.image("cover-\(book.uid)", data: book.coverImage) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(height: tall * 0.96)
                .clipShape(RoundedRectangle(cornerRadius: 3))
        } else {
            TextSpine(book: book, width: book.spineWidth, height: tall)
        }
    }
}

struct TextSpine: View {
    var book: Book
    var width: CGFloat
    var height: CGFloat

    var body: some View {
        let color = book.spineColor
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(
                    LinearGradient(
                        colors: [color.opacity(0.78), color, color.opacity(0.7)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            VStack(spacing: 0) {
                Rectangle().fill(Theme.amber.opacity(0.55)).frame(height: 1.5).padding(.top, 7)
                Spacer()
                Rectangle().fill(Theme.amber.opacity(0.55)).frame(height: 1.5).padding(.bottom, 7)
            }
            .padding(.horizontal, 3)
            Text(book.title)
                .font(.system(size: min(13, max(8, width * 0.42)), weight: .semibold, design: .serif))
                .foregroundStyle(Theme.cream.opacity(0.95))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: max(10, height - 26), height: width)
                .rotationEffect(.degrees(-90))
        }
        .frame(width: width, height: height)
    }
}

/// Miniatura para listas e cartões.
struct BookThumb: View {
    var book: Book
    var size: CGFloat = 52

    var body: some View {
        Group {
            if let image = ImageCache.shared.image("cover-\(book.uid)", data: book.coverImage) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let image = ImageCache.shared.image("spine-\(book.uid)", data: book.spineImage) {
                ZStack {
                    book.spineColor.opacity(0.4)
                    Image(uiImage: image).resizable().scaledToFit()
                }
            } else {
                ZStack {
                    book.spineColor
                    Text(String(book.title.prefix(1)).uppercased())
                        .font(Theme.title(size * 0.42))
                        .foregroundStyle(Theme.cream.opacity(0.9))
                }
            }
        }
        .frame(width: size * 0.72, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }
}

struct BookRow: View {
    var book: Book

    var body: some View {
        HStack(spacing: 12) {
            BookThumb(book: book)
            VStack(alignment: .leading, spacing: 3) {
                Text(book.title)
                    .font(Theme.text(16, .semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                if !book.author.isEmpty {
                    Text(book.author).font(Theme.text(13)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                HStack(spacing: 5) {
                    Image(systemName: book.isPlaced ? "mappin.and.ellipse" : "shippingbox")
                    Text(book.addressText)
                    if book.isRare { Image(systemName: "crown.fill").foregroundStyle(Theme.amber) }
                }
                .font(Theme.text(12, .medium))
                .foregroundStyle(book.isPlaced ? Theme.sage : Theme.clay)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

/// Mapa pequeno das estantes. Serve para mostrar onde o livro está e para escolher um lugar.
struct ShelfMap: View {
    var modules: Int
    var shelves: Int
    var counts: [String: Int] = [:]
    var selected: ShelfRef?
    var onPick: ((ShelfRef) -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(0..<modules, id: \.self) { module in
                VStack(spacing: 4) {
                    Text(Shelving.letter(module))
                        .font(Theme.text(12, .bold))
                        .foregroundStyle(Theme.muted)
                    ForEach(0...shelves, id: \.self) { shelf in
                        cell(ShelfRef(module: module, shelf: shelf))
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func cell(_ ref: ShelfRef) -> some View {
        let isSelected = selected == ref
        let count = counts[ref.id] ?? 0
        return Button {
            onPick?(ref)
        } label: {
            RoundedRectangle(cornerRadius: 5)
                .fill(isSelected ? Theme.amber : Theme.line.opacity(count > 0 ? 1 : 0.45))
                .frame(height: ref.shelf == 0 ? 14 : 24)
                .overlay {
                    if onPick != nil {
                        Text(ref.shelf == 0 ? "topo" : "\(count)")
                            .font(Theme.text(10, .bold))
                            .foregroundStyle(isSelected ? Theme.bg : Theme.muted)
                    }
                }
                .scaleEffect(isSelected ? 1.06 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
        }
        .buttonStyle(.plain)
        .disabled(onPick == nil)
        .accessibilityLabel(ref.label)
    }
}

extension Array where Element == Book {
    /// Quantos livros há em cada prateleira, pela chave "estante-prateleira".
    var shelfCounts: [String: Int] {
        var result: [String: Int] = [:]
        for book in self where book.isPlaced {
            result[ShelfRef(module: book.module, shelf: book.shelf).id, default: 0] += 1
        }
        return result
    }
}
