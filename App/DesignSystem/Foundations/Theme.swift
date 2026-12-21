import SwiftUI

/// Colours of the approved design. Everything is neutral: colour comes from the books.
extension Color {
    static let surface = Color(hex: "1C1C1F")
    static let surfaceRaised = Color(hex: "242428")
    static let field = Color(hex: "2A2A2E")
    static let control = Color(hex: "333338")
    static let track = Color(hex: "3A3A40")
    static let sheet = Color(hex: "141416")
    static let shelfNiche = Color(hex: "0B0B0C")

    static let separator = Color(hex: "1F1F23")
    static let separatorRaised = Color(hex: "2D2D32")

    static let highlight = Color(hex: "F2F2F4")
    static let textSecondary = Color(hex: "B4B4BC")
    static let textTertiary = Color(hex: "9A9AA3")
    static let textBody = Color(hex: "C9C9D0")

    static let success = Color(hex: "34C36A")
    static let detected = Color(hex: "4CD07D")
    static let warning = Color(hex: "FFC24B")
}

extension Animation {
    static let sheet = Animation.spring(response: 0.42, dampingFraction: 0.86)
    static let quick = Animation.spring(response: 0.28, dampingFraction: 0.85)
}

enum Haptics {
    @MainActor static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    @MainActor static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    @MainActor static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    @MainActor static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    @MainActor static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}
