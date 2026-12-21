import Foundation
import Testing

@testable import Folium

struct RelativeDayFormatTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return calendar
    }()

    private static func date(day: Int, hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test(arguments: [
        (date(day: 21, hour: 8, minute: 5), "Hoje, 8h05"),
        // Less than 24 hours ago, but on the day before.
        (date(day: 20, hour: 23, minute: 50), "Ontem, 23h50"),
        (date(day: 12, hour: 18, minute: 12), "12 de dez., 18h12"),
    ])
    func `days are counted by the calendar`(_ date: Date, _ expected: String) {
        let format = RelativeDayFormat(calendar: Self.calendar, now: Self.date(day: 21, hour: 9, minute: 0))
        #expect(format.format(date) == expected)
    }
}
