import ActivityKit
import Foundation

nonisolated struct Home: Codable {
    let address: String
    let postcode: String
    let url: URL
    let days: [CollectionDay]
    let checked: Date
}

@MainActor
enum ReminderPlan {
    struct Entry: Equatable {
        let day: CollectionDay
        let start: Date
        let stage: Reminder.Stage
    }

    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: "remindersEnabled") }
        set { UserDefaults.standard.set(newValue, forKey: "remindersEnabled") }
    }

    static func initializePreference(in defaults: UserDefaults = .standard) {
        // Existing installations already scheduled reminders automatically.
        if defaults.object(forKey: "remindersEnabled") == nil {
            defaults.set(defaults.data(forKey: "home") != nil, forKey: "remindersEnabled")
        }
    }

    static func reset(for home: Home, in defaults: UserDefaults = .standard) {
        defaults.set(false, forKey: "remindersEnabled")
        defaults.removeObject(forKey: "finished-\(home.url.lastPathComponent)")
    }

    static var minutes: Int {
        get { UserDefaults.standard.object(forKey: "reminderMinutes") as? Int ?? 19 * 60 }
        set { UserDefaults.standard.set(newValue, forKey: "reminderMinutes") }
    }

    static func finish(_ day: CollectionDay, for home: Home) {
        UserDefaults.standard.set(day.date, forKey: "finished-\(home.url.lastPathComponent)")
    }

    static func next(days: [CollectionDay], after finished: Date, now: Date, minutes: Int) -> Entry? {
        for day in days where day.date > finished {
            let start = day.reminder(minutes: minutes)
            if start > now { return Entry(day: day, start: start, stage: .evening) }
        }
        return nil
    }

    // LiveActivityIntent runs in the app process and uses the same saved calendar.
    static func sync(home: Home, ending: String? = nil) async throws -> Entry? {
        guard enabled else { return nil }
        let property = home.url.lastPathComponent
        let finished = UserDefaults.standard.object(forKey: "finished-\(property)") as? Date ?? .distantPast
        let activities = Activity<Reminder>.activities.filter {
            !$0.attributes.preview && $0.id != ending && $0.activityState != .ended && $0.activityState != .dismissed
        }
        // Refreshes and time edits must never replace an active or snoozed reminder.
        let current = activities.first {
            let item = $0.attributes
            return item.property == property && item.day.date > finished &&
                ($0.activityState != .pending || item.stage != .evening)
        }
        let desired = current.map {
            Entry(day: $0.attributes.day, start: $0.content.state.start, stage: $0.attributes.stage)
        } ?? next(days: home.days, after: finished, now: .now, minutes: minutes)
        var kept = false
        for activity in activities {
            let item = activity.attributes
            let entry = Entry(day: item.day, start: activity.content.state.start, stage: item.stage)
            if !kept && item.property == property && entry == desired {
                kept = true
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard enabled else { return nil }
        if !kept, let desired {
            try Reminder(day: desired.day, property: property, stage: desired.stage).schedule(at: desired.start)
        }
        return desired
    }
}
