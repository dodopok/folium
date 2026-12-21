import Foundation

/// Validates and normalizes ISBN-10 and ISBN-13 codes.
struct ISBN: Hashable {
    /// Always the 13-digit form.
    let value: String

    init?(_ text: String) {
        let digits = text.uppercased().filter { $0.isASCII && ($0.isNumber || $0 == "X") }
        switch digits.count {
        case 13 where Self.isValid13(digits): value = digits
        case 10 where Self.isValid10(digits): value = Self.convertTo13(digits)
        default: return nil
        }
    }

    /// Finds the first valid ISBN inside free text, such as the back cover read by the camera.
    static func first(in text: String) -> ISBN? {
        let pattern = /(?:97[89][\s\-]?)?\d[\d\s\-]{7,14}[\dXx]/
        return text.matches(of: pattern).lazy.compactMap { ISBN(String($0.output)) }.first
    }

    private static func isValid13(_ digits: String) -> Bool {
        guard digits.hasPrefix("978") || digits.hasPrefix("979"), !digits.contains("X") else { return false }
        return checkDigit13(digits.prefix(12)) == digits.last
    }

    private static func isValid10(_ digits: String) -> Bool {
        guard !digits.dropLast().contains("X") else { return false }
        let sum = digits.enumerated().reduce(0) { sum, item in
            sum + (10 - item.offset) * (item.element == "X" ? 10 : item.element.wholeNumberValue ?? 0)
        }
        return sum.isMultiple(of: 11)
    }

    private static func convertTo13(_ digits: String) -> String {
        let body = "978" + digits.prefix(9)
        return body + String(checkDigit13(body))
    }

    private static func checkDigit13(_ body: some StringProtocol) -> Character {
        let sum = body.enumerated().reduce(0) { sum, item in
            sum + (item.element.wholeNumberValue ?? 0) * (item.offset.isMultiple(of: 2) ? 1 : 3)
        }
        return Character(String((10 - sum % 10) % 10))
    }
}
