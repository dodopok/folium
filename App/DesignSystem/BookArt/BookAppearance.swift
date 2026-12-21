import UIKit

/// Typeface, colours and proportions of a book. They come from the real cover when there is one and from a stable
/// number when there is not, so a book always looks the same.
struct BookAppearance {
    /// What is printed on the spine besides the title.
    enum SpineOrnament: Int, CaseIterable {
        case none, footerBand, thinRules, headerBand
    }

    enum PublisherMark: Int, CaseIterable {
        case circle, square, arch, leaf
    }

    let background: String
    let foreground: String
    let accent: String
    let typeface: SpineTypeface
    /// From 0 to 7. The first half favours cover art on the spine and the second half favours ornaments.
    let variant: Int
    let mark: PublisherMark
    let title: String
    let author: String

    private static let backgrounds = [
        "16171A", "1B1C20", "22252B", "1D2A44", "233B5E", "2F5B86", "5E8AA8", "A9BFC9", "1F3D36", "35594A", "6B7A4E",
        "9AA27C", "5A1F27", "7C2B31", "A63A34", "C75B39", "D08A35", "DDB24B", "E7D9B4", "EFE9DC", "F4F1EA", "FFFFFF",
        "EDEBE6", "D9CFBD", "B79C78", "6E4E37", "3A2A24", "4B3A5E", "7D5C86", "C98CA0",
    ]
    private static let foregroundsOnLight = ["1A1A1C", "1A1A1C", "6B1F24", "1D2A44"]
    private static let foregroundsOnDark = ["FFFFFF", "F3EFE6", "F3EFE6", "E3C27E"]
    private static let accentsOnLight = ["7C2B31", "1D2A44", "D08A35", "35594A"]
    private static let accentsOnDark = ["D08A35", "DDB24B", "A9BFC9", "C75B39"]

    init(_ book: Book) {
        func pick<Element>(_ options: [Element], salt: Int) -> Element {
            options[stableHash(book.artSeed, salt: salt) % options.count]
        }
        let colors = book.spineColors ?? []
        background = colors.first ?? pick(Self.backgrounds, salt: 3)
        let isLight = RGB(hex: background).luminance > 0.55
        foreground =
            colors.count > 1 ? colors[1] : pick(isLight ? Self.foregroundsOnLight : Self.foregroundsOnDark, salt: 5)
        accent = colors.count > 2 ? colors[2] : pick(isLight ? Self.accentsOnLight : Self.accentsOnDark, salt: 6)
        typeface = pick(SpineTypeface.all, salt: 7)
        variant = stableHash(book.artSeed, salt: 9) % 8
        mark = pick(PublisherMark.allCases, salt: 11)
        title = BookTitle.short(book.title)
        // Long names are reduced to the surname.
        let name = book.mainAuthor
        author = name.count > 15 ? name.split(separator: " ").last.map(String.init) ?? name : name
    }

    var displayTitle: String { typeface.isUppercased ? title.uppercased() : title }

    var ornament: SpineOrnament {
        switch variant {
        case 5: .footerBand
        case 6: .thinRules
        case 7: .headerBand
        default: .none
        }
    }

    var tone: BookTone { BookTone(RGB(hex: background)) }
}

struct SpineTypeface: Hashable {
    let fontName: String
    /// Weight for variable fonts, or `nil` for static ones.
    var weight: CGFloat?
    var isUppercased = false

    static let all = [
        SpineTypeface(fontName: "Oswald-Regular", weight: 500, isUppercased: true),
        SpineTypeface(fontName: "BarlowCondensed-SemiBold"),
        SpineTypeface(fontName: "EBGaramond-Regular", weight: 600),
        SpineTypeface(fontName: "PlayfairDisplay-Regular", weight: 700),
        SpineTypeface(fontName: "LibreFranklin-Thin", weight: 700),
        SpineTypeface(fontName: "ArchivoNarrow-Regular", weight: 700),
        SpineTypeface(fontName: "EBGaramond-Regular", weight: 600, isUppercased: true),
        SpineTypeface(fontName: "BarlowCondensed-Bold", isUppercased: true),
    ]

    /// Four-character code of the "wght" axis of variable fonts.
    private static let weightAxis = 0x7767_6874

    func font(size: CGFloat, isLight: Bool = false) -> UIFont {
        let name = isLight && fontName == "BarlowCondensed-Bold" ? "BarlowCondensed-SemiBold" : fontName
        var descriptor = UIFontDescriptor(name: name, size: size)
        if let weight {
            let variation = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
            descriptor = descriptor.addingAttributes([
                variation: [Self.weightAxis: isLight ? min(weight, 500) : weight]
            ])
        }
        return UIFont(descriptor: descriptor, size: size)
    }
}

/// Colour families used to filter the bookcase.
enum BookTone: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, blue, pink, dark, light

    var id: String { rawValue }

    var label: String {
        switch self {
        case .red: "Vermelho"
        case .orange: "Laranja"
        case .yellow: "Amarelo"
        case .green: "Verde"
        case .blue: "Azul"
        case .pink: "Rosa"
        case .dark: "Escuro"
        case .light: "Claro"
        }
    }

    var hex: String {
        switch self {
        case .red: "C23A34"
        case .orange: "DA8236"
        case .yellow: "E5BE45"
        case .green: "3F8461"
        case .blue: "3B72AE"
        case .pink: "BD6C93"
        case .dark: "3A3A40"
        case .light: "EDEAE2"
        }
    }

    /// The book that best represents each colour.
    static func examples(in books: [Book]) -> [BookTone: Book] {
        var closest: [BookTone: (book: Book, distance: CGFloat)] = [:]
        for book in books {
            let look = BookAppearance(book), tone = look.tone
            let distance = RGB(hex: look.background).distance(to: RGB(hex: tone.hex))
            if distance < closest[tone]?.distance ?? .infinity { closest[tone] = (book, distance) }
        }
        return closest.mapValues(\.book)
    }

    init(_ color: RGB) {
        let brightest = max(color.red, color.green, color.blue)
        let range = brightest - min(color.red, color.green, color.blue)
        if brightest < 0.28 || (range < 0.09 && brightest < 0.6) {
            self = .dark
            return
        }
        if range / brightest < 0.24, brightest > 0.6 {
            self = .light
            return
        }
        switch Self.hue(color, brightest: brightest, range: range) {
        case ..<16, 345...: self = .red
        case ..<36: self = .orange
        case ..<62: self = .yellow
        case ..<192: self = .green
        case ..<252: self = .blue
        default: self = .pink
        }
    }

    /// Hue in degrees, from 0 to 360.
    private static func hue(_ color: RGB, brightest: CGFloat, range: CGFloat) -> CGFloat {
        let sector: CGFloat
        if brightest == color.red {
            sector = ((color.green - color.blue) / range + 6).truncatingRemainder(dividingBy: 6)
        } else if brightest == color.green {
            sector = (color.blue - color.red) / range + 2
        } else {
            sector = (color.red - color.green) / range + 4
        }
        return sector * 60
    }
}

/// Colours of comics that have no photo yet.
struct ComicAppearance {
    let background: String
    let foreground: String

    private static let palette = [
        ComicAppearance(background: "C8283C", foreground: "FFFFFF"),
        ComicAppearance(background: "E9B62F", foreground: "1A1A1C"),
        ComicAppearance(background: "22609F", foreground: "FFFFFF"),
        ComicAppearance(background: "2C7A4C", foreground: "FFFFFF"),
        ComicAppearance(background: "D9748F", foreground: "1A1A1C"),
        ComicAppearance(background: "6A4191", foreground: "FFFFFF"),
    ]

    private init(background: String, foreground: String) {
        self.background = background
        self.foreground = foreground
    }

    init(issue: Int) { self = Self.palette[stableHash(issue, salt: 5) % Self.palette.count] }
    init(_ comic: Comic) { self.init(issue: comic.isMonicaJovem ? comic.number : comic.number + comic.series.count) }
}
