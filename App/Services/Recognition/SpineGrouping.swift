import CoreGraphics
import Foundation

/// Gathers the lines that belong to the same spine.
enum SpineGrouping {
    static func spines(from lines: [TextLine]) -> [RecognizedSpine] {
        let readable = lines.filter { $0.confidence > 0.25 && $0.text.count(where: \.isLetter) > 2 }
        let shelf = MainShelf(readable)
        let standingGroups = groups(of: readable.filter { $0.direction != .horizontal && shelf.contains($0) })
        // Horizontal text over a standing spine is part of its art, not a book lying flat.
        let flatLines = readable.filter { line in
            line.direction == .horizontal && shelf.contains(line)
                && !standingGroups.contains { $0.carriesOnItsSpine(line) }
        }
        let standing = standingGroups.compactMap { spine(from: $0.lines, isLyingFlat: false) }
        let flat = groups(of: flatLines).compactMap { spine(from: $0.lines, isLyingFlat: true) }
        return standing.sorted { $0.box.midX < $1.box.midX } + flat.sorted { $0.box.midY > $1.box.midY }
    }

    /// The photo is read in several positions. Puts the most convincing reading first and keeps the others.
    private static func spine(from lines: [TextLine], isLyingFlat: Bool) -> RecognizedSpine? {
        let readings = PhotoTurn.allCases
            .map { turn in lines.filter { $0.turn == turn } }
            .filter { !$0.isEmpty }
            .sorted { strength($0) > strength($1) }
            .map { reading(from: $0, isLyingFlat: isLyingFlat) }
        guard var best = readings.first else { return nil }
        best.alternatives = Array(readings.dropFirst())
        return best
    }

    private static func strength(_ lines: [TextLine]) -> Float {
        lines.reduce(0) { $0 + $1.confidence * Float($1.text.count(where: \.isLetter)) }
    }

    /// The longest lines tell best where each spine is and how it leans, so they are placed first.
    private static func groups(of lines: [TextLine]) -> [SpineLines] {
        var groups: [SpineLines] = []
        for line in lines.sorted(by: { $0.length > $1.length }) {
            let closest = groups.indices.map { (index: $0, overlap: groups[$0].main.strip.overlap(with: line.strip)) }
                .max { $0.overlap < $1.overlap }
            if let closest, closest.overlap > 0.35 {
                groups[closest.index].lines.append(line)
            } else {
                groups.append(SpineLines(main: line))
            }
        }
        // A title in two lines makes two groups.
        var joined: [SpineLines] = []
        for group in groups {
            if let index = joined.firstIndex(where: { $0.isSameSpine(as: group) }) {
                joined[index].lines += group.lines
            } else {
                joined.append(group)
            }
        }
        return joined
    }

    private static func reading(from lines: [TextLine], isLyingFlat: Bool) -> RecognizedSpine {
        let box = lines.dropFirst().reduce(lines[0].box) { $0.union($1.box) }
        // Publishers sometimes turn their logo the other way; the longest text decides.
        let direction = lines.max { strength([$0]) < strength([$1]) }?.direction ?? .topToBottom
        let ordered = lines.sorted { lhs, rhs in
            switch direction {
            case .horizontal: lhs.box.minX < rhs.box.minX
            case .bottomToTop: lhs.box.maxY > rhs.box.maxY
            case .topToBottom: lhs.box.minY < rhs.box.minY
            }
        }
        let largest = ordered.map(\.letterHeight).max() ?? 0
        return RecognizedSpine(
            box: box, title: ordered.filter { $0.letterHeight > largest * 0.7 }.map(\.text).joined(separator: " "),
            isLyingFlat: isLyingFlat, transcript: ordered.map(\.text).joined(separator: " "), direction: direction,
            isApproximate: true)
    }
}

/// The lines found so far on one spine.
private struct SpineLines {
    let main: TextLine
    var lines: [TextLine]

    init(main: TextLine) {
        self.main = main
        lines = [main]
    }

    /// The two lines of a title are close together and alike, or something wider, such as the author, covers both.
    func isSameSpine(as other: SpineLines) -> Bool {
        covers(other) || other.covers(self)
            || lines.contains { line in other.lines.contains { line.isNextLine(of: $0) } }
    }

    private func covers(_ other: SpineLines) -> Bool {
        lines.contains { line in
            line.strip.width > other.main.strip.width && line.strip.overlap(with: other.main.strip) > 0.7
        }
    }

    /// Whether a horizontal line, such as the publisher at the foot, is printed on this standing spine.
    func carriesOnItsSpine(_ line: TextLine) -> Bool {
        let top = lines.map(\.box.minY).min() ?? 0
        let margin = 0.005 + main.strip.width / 2
        return line.box.midY > top && abs(main.strip.center(at: line.box.midY) - line.box.midX) < margin
    }
}

/// The band of the photo with the shelf that was photographed. The shelves above and below show up cut at the edges.
private struct MainShelf {
    private var top: CGFloat = 0
    private var bottom: CGFloat = 1

    /// Space without text that separates two shelves. Smaller gaps are between the words of a spine.
    private static let gap: CGFloat = 0.03
    private static let edge: CGFloat = 0.05
    /// With fewer lines, there is no telling which shelf is the main one.
    private static let minimumLines = 3

    init(_ lines: [TextLine]) {
        var bands: [(top: CGFloat, bottom: CGFloat, text: CGFloat, count: Int)] = []
        for line in lines.filter({ $0.direction != .horizontal }).sorted(by: { $0.box.minY < $1.box.minY }) {
            if let last = bands.last, line.box.minY < last.bottom + Self.gap {
                bands[bands.count - 1] = (
                    last.top, max(last.bottom, line.box.maxY), last.text + line.length, last.count + 1
                )
            } else {
                bands.append((line.box.minY, line.box.maxY, line.length, 1))
            }
        }
        guard let main = bands.max(by: { $0.text < $1.text }), main.count >= Self.minimumLines else { return }
        top = bands.filter { $0.bottom < main.top && $0.top < Self.edge }.map(\.bottom).max() ?? 0
        // Nothing of this shelf is lower than its standing books.
        bottom = bands.filter { $0.top > main.bottom && $0.bottom > 1 - Self.edge }.map(\.top).min() ?? 1
        if main.bottom + Self.gap < 1 { bottom = min(bottom, main.bottom + Self.gap * 2) }
    }

    func contains(_ line: TextLine) -> Bool { line.box.midY >= top && line.box.midY <= bottom }
}

/// The strip of the photo that a line of text would cover if it went on in both directions.
private struct Strip {
    let anchor: CGPoint
    let lean: CGFloat
    let width: CGFloat
    /// Length of the text that defines the strip.
    let length: CGFloat

    /// Middle of the strip at a certain point along it.
    func center(at position: CGFloat) -> CGFloat { anchor.x + lean * (position - anchor.y) }

    /// Shared part, relative to the narrower strip. The longer text decides the lean, as short ones measure it badly.
    func overlap(with other: Strip) -> CGFloat {
        let (long, short) = length >= other.length ? (self, other) : (other, self)
        let distance = abs(long.center(at: short.anchor.y) - short.anchor.x)
        let narrowest = min(long.width, short.width)
        guard narrowest > 0 else { return 0 }
        return min(narrowest, (long.width + short.width) / 2 - distance) / narrowest
    }
}

extension TextLine {
    fileprivate var length: CGFloat { direction == .horizontal ? box.width : box.height }

    /// Lines of two books are further apart, because of the margins of both spines.
    fileprivate func isNextLine(of other: TextLine) -> Bool {
        guard turn == other.turn, direction == other.direction else { return false }
        let heights = (min(letterHeight, other.letterHeight), max(letterHeight, other.letterHeight))
        guard heights.0 > heights.1 * 0.65, strip.overlap(with: other.strip) > -0.25 else { return false }
        let shared = min(end, other.end) - max(start, other.start)
        return shared > 0.7 * min(length, other.length)
    }

    private var start: CGFloat { direction == .horizontal ? box.minX : box.minY }
    private var end: CGFloat { start + length }

    /// In the strip, `x` goes across the text and `y` goes along it.
    fileprivate var strip: Strip {
        Strip(
            anchor: direction == .horizontal
                ? CGPoint(x: box.midY, y: box.midX) : CGPoint(x: box.midX, y: box.midY),
            lean: lean, width: letterHeight, length: length)
    }
}
