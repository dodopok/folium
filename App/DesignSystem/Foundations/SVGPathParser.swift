import CoreGraphics

/// Reads the subset of SVG path data used by the icons: M, L, H, V, C, S, A and Z, absolute or relative.
struct SVGPathParser {
    private let characters: [Character]
    private var index = 0
    private let path = CGMutablePath()

    static func path(from data: String) -> CGPath {
        var parser = SVGPathParser(data)
        parser.parse()
        return parser.path
    }

    private init(_ data: String) { characters = Array(data) }

    private mutating func parse() {
        var command: Character = "M"
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastControl = CGPoint.zero

        while skipSeparators() {
            if characters[index].isLetter {
                command = characters[index]
                index += 1
            }
            let isRelative = command.isLowercase
            let origin = isRelative ? current : .zero

            switch Character(command.uppercased()) {
            case "M":
                current = readPoint(from: origin)
                subpathStart = current
                path.move(to: current)
                // Pairs that follow a move are lines.
                command = isRelative ? "l" : "L"
            case "L":
                current = readPoint(from: origin)
                path.addLine(to: current)
            case "H":
                current.x = readNumber() + origin.x
                path.addLine(to: current)
            case "V":
                current.y = readNumber() + origin.y
                path.addLine(to: current)
            case "C":
                let control1 = readPoint(from: origin)
                lastControl = readPoint(from: origin)
                current = readPoint(from: origin)
                path.addCurve(to: current, control1: control1, control2: lastControl)
            case "S":
                let control1 = CGPoint(x: 2 * current.x - lastControl.x, y: 2 * current.y - lastControl.y)
                lastControl = readPoint(from: origin)
                current = readPoint(from: origin)
                path.addCurve(to: current, control1: control1, control2: lastControl)
            case "A":
                let radius = abs(readNumber())
                _ = readNumber()  // The icons only use circular arcs, so the second radius…
                _ = readNumber()  // …and the rotation do not matter.
                let isLarge = readFlag()
                let isClockwise = readFlag()
                let end = readPoint(from: origin)
                addArc(from: current, to: end, radius: radius, isLarge: isLarge, isClockwise: isClockwise)
                current = end
            case "Z":
                path.closeSubpath()
                current = subpathStart
            default:
                index += 1
            }
        }
    }

    // MARK: - Scanning

    /// Returns `false` at the end of the data.
    private mutating func skipSeparators() -> Bool {
        while index < characters.count, characters[index] == " " || characters[index] == "," { index += 1 }
        return index < characters.count
    }

    private mutating func readFlag() -> Bool {
        guard skipSeparators() else { return false }
        defer { index += 1 }
        return characters[index] == "1"
    }

    private mutating func readPoint(from origin: CGPoint) -> CGPoint {
        let x = readNumber()
        let y = readNumber()
        return CGPoint(x: x + origin.x, y: y + origin.y)
    }

    /// Numbers may be glued together: "1.9.6" is 1.9 and 0.6, "3-2" is 3 and -2.
    private mutating func readNumber() -> CGFloat {
        guard skipSeparators() else { return 0 }
        var text = ""
        scan: while index < characters.count {
            let character = characters[index]
            switch character {
            case "-" where text.isEmpty: break
            case "." where !text.contains("."): break
            case _ where character.isNumber: break
            default: break scan
            }
            text.append(character)
            index += 1
        }
        return CGFloat(Double(text) ?? 0)
    }

    private func addArc(from start: CGPoint, to end: CGPoint, radius: CGFloat, isLarge: Bool, isClockwise: Bool) {
        let distance = hypot(end.x - start.x, end.y - start.y)
        guard distance > 0 else { return }
        let radius = max(radius, distance / 2)
        let height = sqrt(max(0, radius * radius - distance * distance / 4))
        let side: CGFloat = isLarge == isClockwise ? -1 : 1
        let center = CGPoint(
            x: (start.x + end.x) / 2 - side * height * (end.y - start.y) / distance,
            y: (start.y + end.y) / 2 + side * height * (end.x - start.x) / distance
        )
        path.addArc(
            center: center, radius: radius,
            startAngle: atan2(start.y - center.y, start.x - center.x),
            endAngle: atan2(end.y - center.y, end.x - center.x),
            clockwise: !isClockwise
        )
    }
}
