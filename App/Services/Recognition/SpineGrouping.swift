import CoreGraphics
import Foundation

/// Gathers the lines that belong to the same spine.
enum SpineGrouping {
    static func spines(from lines: [TextLine]) -> [RecognizedSpine] {
        let readable = lines.filter { $0.confidence > 0.25 && $0.text.count(where: \.isLetter) > 2 }
        let standing = groups(of: readable.filter { $0.direction != .horizontal }, span: \.xSpan)
            .compactMap { spine(from: $0, isLyingFlat: false) }
        // Horizontal text over a standing spine is part of its art, not a book lying flat.
        let flat = groups(of: readable.filter { $0.direction == .horizontal }, span: \.ySpan)
            .compactMap { spine(from: $0, isLyingFlat: true) }
            .filter { row in !standing.contains { $0.box.insetBy(dx: -0.005, dy: 0).intersects(row.box) } }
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

    private static func groups(of lines: [TextLine], span: (TextLine) -> ClosedRange<CGFloat>) -> [[TextLine]] {
        var groups: [(span: ClosedRange<CGFloat>, lines: [TextLine])] = []
        for line in lines.sorted(by: { span($0).lowerBound < span($1).lowerBound }) {
            let current = span(line)
            if let last = groups.indices.last, groups[last].span.overlap(with: current) > 0.35 {
                let merged =
                    min(
                        groups[last].span.lowerBound, current.lowerBound)...max(
                        groups[last].span.upperBound, current.upperBound)
                groups[last] = (merged, groups[last].lines + [line])
            } else {
                groups.append((current, [line]))
            }
        }
        return groups.map(\.lines)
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
            isLyingFlat: isLyingFlat, transcript: ordered.map(\.text).joined(separator: " "), direction: direction)
    }
}

extension TextLine {
    fileprivate var xSpan: ClosedRange<CGFloat> { box.minX...box.maxX }
    fileprivate var ySpan: ClosedRange<CGFloat> { box.minY...box.maxY }
}

extension ClosedRange<CGFloat> {
    /// Shared part, relative to the smaller range.
    fileprivate func overlap(with other: ClosedRange<CGFloat>) -> CGFloat {
        let shared = Swift.min(upperBound, other.upperBound) - Swift.max(lowerBound, other.lowerBound)
        let smallest = Swift.min(upperBound - lowerBound, other.upperBound - other.lowerBound)
        return smallest > 0 ? shared / smallest : 0
    }
}
