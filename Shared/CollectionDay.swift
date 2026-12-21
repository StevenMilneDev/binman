import Foundation

nonisolated struct CollectionDay: Codable, Identifiable, Hashable {
    var date: Date
    var bins: String
    var id: Date { date }

    static var uk: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }

    var reminder: Date { reminder(minutes: 19 * 60) }

    func reminder(minutes: Int) -> Date {
        let previous = Self.uk.date(byAdding: .day, value: -1, to: date)!
        return Self.uk.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: previous)!
    }
}
