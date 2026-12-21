import SwiftUI

/// Miniature of the bookcase with twenty cells, lit where there is something to show.
struct MiniBookcase: View {
    struct Style {
        var cell = CGSize(width: 19, height: 9)
        var spacing: CGFloat = 2
        var cornerRadius: CGFloat = 2
        var litColor = Color.white

        static let regular = Style()
        static let map = Style(
            cell: CGSize(width: 22, height: 8.6), spacing: 2, cornerRadius: 1.5, litColor: Color(hex: "8E8E98"))
    }

    let litShelves: Set<ShelfID>
    var style = Style.regular

    var body: some View {
        let columns = CGFloat(Bookcase.modules.count)
        let rows = CGFloat(Bookcase.levels.count)
        Canvas { context, _ in
            for shelf in Bookcase.shelves {
                let origin = CGPoint(
                    x: CGFloat(shelf.moduleIndex) * (style.cell.width + style.spacing),
                    y: CGFloat(shelf.level - 1) * (style.cell.height + style.spacing)
                )
                let cell = Path(roundedRect: CGRect(origin: origin, size: style.cell), cornerRadius: style.cornerRadius)
                context.fill(cell, with: .color(litShelves.contains(shelf) ? style.litColor : .track))
            }
        }
        .frame(
            width: columns * style.cell.width + (columns - 1) * style.spacing,
            height: rows * style.cell.height + (rows - 1) * style.spacing
        )
        .accessibilityHidden(true)
    }
}
