import Foundation

/// "Hoje, 19h40", "Ontem, 8h05", "12 de dez., 18h12".
struct RelativeDayFormat: FormatStyle {
    var calendar = Calendar.current
    var now = Date()

    func format(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let time = String(format: "%dh%02d", parts.hour ?? 0, parts.minute ?? 0)
        let daysAgo = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)
        ).day
        switch daysAgo {
        case 0: return "Hoje, \(time)"
        case 1: return "Ontem, \(time)"
        default:
            var style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "pt_BR"))
            style.timeZone = calendar.timeZone
            return "\(date.formatted(style)), \(time)"
        }
    }
}

extension FormatStyle where Self == RelativeDayFormat {
    static var relativeDay: RelativeDayFormat { RelativeDayFormat() }
}
