import Testing
import UIKit

@testable import Folium

struct AppearanceTests {
    @Test func `a book always looks the same`() {
        let first = BookAppearance(.sample("1")), second = BookAppearance(.sample("1"))
        #expect(first.background == second.background)
        #expect(first.typeface == second.typeface)
    }

    @Test func `real colours take precedence`() {
        var book = Book.sample("1")
        book.spineColors = ["112233", "FFFFFF", "445566"]
        let look = BookAppearance(book)
        #expect([look.background, look.foreground, look.accent] == ["112233", "FFFFFF", "445566"])
    }

    @Test(arguments: [
        ("C23A34", BookTone.red), ("DA8236", .orange), ("E5BE45", .yellow), ("3F8461", .green), ("3B72AE", .blue),
        ("BD6C93", .pink), ("3A3A40", .dark), ("EDEAE2", .light), ("000000", .dark), ("FFFFFF", .light),
    ])
    func `classifies colours by family`(hex: String, tone: BookTone) {
        #expect(BookTone(RGB(hex: hex)) == tone)
    }

    @Test func `every typeface is bundled with the app`() {
        for typeface in SpineTypeface.all { #expect(UIFont(name: typeface.fontName, size: 12) != nil) }
    }

    @Test func `every icon has a drawing inside its grid`() {
        let grid = CGRect(x: 0, y: 0, width: Icon.gridSize, height: Icon.gridSize)
        for icon in Icon.allCases {
            #expect(!icon.path.isEmpty)
            #expect(grid.contains(icon.path.boundingRect), "\(icon)")
        }
    }

    @Test func `reads the dominant colour of a cover`() throws {
        let colors = try #require(SpinePalette.colors(from: TestSupport.image(.red)))
        #expect(BookTone(RGB(hex: colors[0])) == .red)
        #expect(colors[1] == "FFFFFF")
    }
}

struct SpineTextFitterTests {
    private func fit(_ title: String, thickness: CGFloat, length: CGFloat = 96) -> SpineTextFitter.Result {
        SpineTextFitter(typeface: SpineTypeface.all[4], color: .white, thickness: thickness, length: length).fit(title)
    }

    @Test(arguments: [8, 12, 18, 26] as [CGFloat])
    func `never cuts a word`(thickness: CGFloat) {
        let title = "Introdução à História da Teologia Cristã Contemporânea"
        let words = Set(title.split(separator: " "))
        let result = fit(title, thickness: thickness)
        #expect(result.text.string.split(separator: " ").allSatisfy(words.contains))
        #expect(result.text.wrappedSize(width: 97).width <= 97)
    }

    @Test func `short titles use the preferred size`() {
        let result = fit("Fé", thickness: 20)
        #expect(result.fontSize == 11.5)
        #expect(!result.isMultiline)
    }

    @Test func `one long word shrinks until it fits`() {
        let result = fit("Anticonstitucionalissimamente", thickness: 9, length: 40)
        #expect(result.text.size().width <= 40.5)
    }
}
