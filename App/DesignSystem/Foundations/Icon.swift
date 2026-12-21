import SwiftUI

/// Line icons drawn for the app, as SVG path data on a 24-point grid.
enum Icon: String, CaseIterable {
    case back = "M15 5l-7 7 7 7"
    case close = "M6 6l12 12M18 6L6 18"
    case chevron = "M9 5l7 7-7 7"
    case check = "M5 12.5l4.5 4.5L19 7.5"
    case plus = "M12 5v14M5 12h14"
    case search = "M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20.5 20.5L16 16"
    case spines = "M4 4v16M8.5 7v13M13 4v16M16.6 5.2l4 14.6"
    case collections = "M4 4h7v9H4zM14 4h6v5h-6zM14 12h6v8h-6zM4 16h7v4H4z"
    case comics =
        "M12 7.5V20M3 5h5.5A3.5 3.5 0 0 1 12 8.5 3.5 3.5 0 0 1 15.5 5H21v12.5h-6A3 3 0 0 0 12 20a3 3 0 0 0-3-2.5H3z"
    case grid = "M4 4h6.5v6.5H4zM13.5 4H20v6.5h-6.5zM4 13.5h6.5V20H4zM13.5 13.5H20V20h-6.5z"
    case shuffle =
        "M3 17.5h1.6c1.3 0 2.5-.6 3.2-1.7l5.4-7.6c.7-1.1 1.9-1.7 3.2-1.7H21M18 3.5l3 3-3 3M3 6.5h1.9c1.4 0 2.7.8 3.4 2M21 17.5h-4.6c-1.3 0-2.5-.7-3.2-1.8l-.3-.5M18 14.5l3 3-3 3"
    case expand = "M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"
    case star = "M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.9L12 16.9l-5.2 2.8 1-5.9L3.5 9.7l5.9-.9z"
    case camera = "M4 8h3.5L9 5.5h6L16.5 8H20v11H4zM12 10.3a3 3 0 1 0 0 6 3 3 0 0 0 0-6z"
    case photo = "M4 5h16v14H4zM4 16l4.5-4.5 3.5 3.5 3-3 5 5M9 9.5h.01"
    case keyboard = "M3 6h18v12H3zM7 10h.01M11 10h.01M15 10h.01M8 14h8"
    case keyboardDown = "M3 4h18v10H3zM7 7.5h.01M11 7.5h.01M15 7.5h.01M8 10.8h8M9 18l3 3 3-3"
    case flash = "M13 3L5 13.5h6L10 21l8-10.5h-6z"
    case more = "M5 12h.01M12 12h.01M19 12h.01"
    case barcode = "M4 5v14M7.5 5v14M11 5v14M15 5v14M17.5 5v14M20.5 5v14"
    case document = "M6 3.5h9l3.5 3.5v13.5H6zM9 11h6M9 15h6"
    case person =
        "M12 4.5a3.7 3.7 0 1 0 0 7.4 3.7 3.7 0 0 0 0-7.4zM4.5 20c.6-3.6 3.7-5.5 7.5-5.5s6.9 1.9 7.5 5.5"

    static let gridSize: CGFloat = 24

    private static let paths = Dictionary(
        uniqueKeysWithValues: allCases.map { ($0, Path(SVGPathParser.path(from: $0.rawValue))) })

    var path: Path { Self.paths[self] ?? Path() }
}

struct IconView: View {
    let icon: Icon
    let size: CGFloat
    let weight: CGFloat

    init(_ icon: Icon, size: CGFloat = 20, weight: CGFloat = 1.9) {
        self.icon = icon
        self.size = size
        self.weight = weight
    }

    var body: some View {
        let scale = size / Icon.gridSize
        // Tiny icons need slightly heavier strokes to stay readable.
        let lineWidth = weight * scale * (size < 16 ? 1.15 : 1)
        icon.path
            .applying(CGAffineTransform(scaleX: scale, y: scale))
            .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
