import SwiftUI

/// Cover of a book, drawn in the background and kept in memory.
struct BookCover: View {
    let book: Book
    let width: CGFloat
    /// Uses the true proportions of the photo instead of 2 by 3.
    var usesPhotoProportions = false
    @State private var rendered: (key: String, image: UIImage)?
    @Environment(\.displayScale) private var displayScale

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 80_000_000
        return cache
    }()

    /// Changes whenever something visible on the cover changes.
    private var renderKey: String {
        [
            book.id, book.coverPhotoID ?? "", book.title, book.author, book.spineColors?.joined() ?? "",
            "\(Int(width))",
        ].joined(separator: "|")
    }

    /// Known before the photo is decoded, so the cover never changes size on screen.
    private var aspectRatio: CGFloat {
        guard usesPhotoProportions, let proportion = PhotoStore.shared.coverProportion(of: book) else {
            return CoverRenderer.aspectRatio
        }
        return min(1.62, max(1.1, proportion))
    }

    /// Looks in the cache right away: a cover drawn before must not blink.
    private var image: UIImage? {
        if let rendered, rendered.key == renderKey { return rendered.image }
        return Self.cache.object(forKey: renderKey as NSString) ?? rendered?.image
    }

    var body: some View {
        ZStack {
            Color(hex: BookAppearance(book).background)
            if let image {
                Image(uiImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    .transition(.opacity)
            }
            BindingShade()
        }
        .frame(width: width, height: width * aspectRatio)
        .clipShape(RoundedRectangle(cornerRadius: max(3, (width * 0.035).rounded())))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(book.title)
        .accessibilityAddTraits(.isImage)
        .task(id: renderKey) { await render() }
    }

    private func render() async {
        let key = renderKey
        if let cached = Self.cache.object(forKey: key as NSString) {
            rendered = (key, cached)
            return
        }
        let (book, width, scale) = (book, width, displayScale)
        let cover = await Task.detached(priority: .userInitiated) {
            CoverRenderer().cover(of: book, width: width, scale: scale)
        }.value
        let cost = Int(cover.pixelSize.width * cover.pixelSize.height * 4)
        Self.cache.setObject(cover, forKey: key as NSString, cost: cost)
        withAnimation(.easeOut(duration: 0.22)) { rendered = (key, cover) }
    }
}

/// Fold near the spine, the same on every cover.
private struct BindingShade: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.2), location: 0),
                .init(color: .white.opacity(0.16), location: 0.02),
                .init(color: .black.opacity(0.12), location: 0.045),
                .init(color: .clear, location: 0.08),
            ], startPoint: .leading, endPoint: .trailing)
    }
}

/// Blurred cover behind the top of the book page.
struct CoverBackdrop: View {
    let book: Book
    /// Overrides the cover, for books that are not saved yet.
    var photo: UIImage?
    let height: CGFloat
    @State private var backdrop: UIImage?

    var body: some View {
        ZStack {
            Color(hex: BookAppearance(book).background).opacity(0.75)
            if let backdrop {
                Image(uiImage: backdrop).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    .opacity(0.85)
                    .transition(.opacity)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipped()
        .overlay {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.3), location: 0),
                    .init(color: .black.opacity(0.12), location: 0.34),
                    .init(color: .black.opacity(0.72), location: 0.82),
                    .init(color: .black, location: 1),
                ], startPoint: .top, endPoint: .bottom)
        }
        .accessibilityHidden(true)
        .task(id: "\(book.id)|\(book.coverPhotoID ?? "")|\(photo != nil)") {
            let (book, photo) = (book, photo)
            let blurred = await Task.detached(priority: .userInitiated) {
                (photo ?? PhotoStore.shared.cover(of: book, pixels: 300)).flatMap(BackdropRenderer.blurred)
            }.value
            withAnimation(.easeOut(duration: 0.3)) { backdrop = blurred }
        }
    }
}

struct SpineView: View {
    let book: Book
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        Canvas { context, size in
            context.withCGContext {
                let rect = CGRect(x: 0.15, y: 0, width: size.width - 0.3, height: size.height)
                SpineRenderer().drawStanding(book, in: rect, context: $0)
            }
        }
        .frame(width: width, height: height)
        .accessibilityLabel(book.title)
    }
}

/// Short row of spines with one of them raised, as shown on the book page.
struct SpineRow: View {
    struct Item: Hashable {
        var book: Book
        var width: CGFloat
        var height: CGFloat
    }

    let items: [Item]
    var highlightedID: String?
    var onSelect: ((String) -> Void)?

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(items, id: \.book.id) { item in
                let isHighlighted = item.book.id == highlightedID
                SpineView(book: item.book, width: item.width, height: item.height)
                    .opacity(isHighlighted ? 1 : 0.42)
                    .offset(y: isHighlighted ? -7 : 0)
                    .onTapGesture { onSelect?(item.book.id) }
            }
        }
        .animation(.quick, value: highlightedID)
    }
}

/// Cover of a comic: the photo, or the colour of the issue with its number.
struct ComicCover: View {
    let comic: Comic
    var width: CGFloat = 74
    @State private var photo: UIImage?

    private static let aspectRatio: CGFloat = 104.0 / 74

    var body: some View {
        let look = ComicAppearance(comic)
        let height = width * Self.aspectRatio
        ZStack(alignment: .topLeading) {
            Color(hex: look.background)
            if let photo {
                Image(uiImage: photo).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: width, height: height)
                    .clipped()
                    .transition(.opacity)
            } else {
                VStack(alignment: .leading) {
                    Text(comic.series).font(.system(size: width * 0.15, weight: .bold))
                        .lineLimit(3)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text("\(comic.number)").font(.system(size: width * 0.29, weight: .bold)).tracking(-0.5)
                }
                .foregroundStyle(Color(hex: look.foreground))
                .padding(width * 0.11)
            }
            BindingShade()
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(comic.series) \(comic.number)")
        .task(id: comic.coverPhotoID) {
            let id = comic.coverPhotoID
            let image = await Task.detached { id.flatMap { PhotoStore.shared.image($0, pixels: 420) } }.value
            withAnimation(.easeOut(duration: 0.2)) { photo = image }
        }
    }
}
