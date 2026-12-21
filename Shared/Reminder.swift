import Foundation
import ActivityKit
import AppIntents

nonisolated struct Reminder: ActivityAttributes {
    static func activityURL(id: String) -> URL {
        URL(string: "binman://activity")!.appendingPathComponent(id)
    }

    static func activityID(from url: URL) -> String? {
        guard url.scheme == "binman", url.host == "activity", url.pathComponents.count == 2 else { return nil }
        return url.lastPathComponent
    }

    enum Stage: String, Codable { case evening, night, seven, nine }
    let day: CollectionDay
    let property: String
    let stage: Stage
    var preview = false

    struct ContentState: Codable, Hashable {
        let start: Date
        var failed = false
    }

    // Anchor morning times to the collection date even when the night alert fires at midnight.
    func next(at now: Date) -> (stage: Stage, date: Date)? {
        let midnight = CollectionDay.uk.startOfDay(for: day.date)
        if stage == .evening && now < midnight {
            return (.night, min(now.addingTimeInterval(3 * 3600), midnight))
        }
        if stage == .nine { return nil }
        let calendar = CollectionDay.uk
        if stage != .seven, let seven = calendar.date(bySettingHour: 7, minute: 0, second: 0, of: midnight), now < seven {
            return (.seven, seven)
        }
        if let nine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: midnight), now < nine {
            return (.nine, nine)
        }
        return nil
    }

    var canDelay: Bool { stage != .nine }

    @discardableResult
    func schedule(at date: Date) throws -> Activity<Reminder> {
        let alert = AlertConfiguration(title: "\(day.binNames)", body: "Put out \(day.bins)", sound: .default)
        return try Activity.request(attributes: self,
                                    content: ActivityContent(state: ContentState(start: date), staleDate: nil),
                                    style: .standard, alertConfiguration: alert, start: date)
    }
}

struct BinAction: LiveActivityIntent {
    static var title: LocalizedStringResource = "Manage bin reminder"
    @Parameter(title: "Activity") var activityID: String
    @Parameter(title: "Later") var later: Bool

    init() {}
    init(id: String, later: Bool) {
        activityID = id
        self.later = later
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let activity = Activity<Reminder>.activities.first(where: { $0.id == activityID }) else {
            return .result()
        }
        _ = await Reminder.respond(to: activity, later: later)
        return .result()
    }
}

extension Reminder {
    @MainActor
    static func respond(to activity: Activity<Reminder>, later: Bool, now: Date = .now) async -> Bool {
        guard activity.activityState == .active || activity.activityState == .stale else { return true }
        ReminderPlan.initializePreference()
        guard ReminderPlan.enabled else {
            await activity.end(nil, dismissalPolicy: .immediate)
            return true
        }
        let item = activity.attributes
        if later, !item.preview, let next = item.next(at: now) {
            do {
                let followUp = Reminder(day: item.day, property: item.property, stage: next.stage)
                try followUp.schedule(at: next.date)
            } catch {
                var state = activity.content.state
                state.failed = true
                await activity.update(ActivityContent(state: state, staleDate: nil))
                return false
            }
        }
        if !later, !item.preview,
           let data = UserDefaults.standard.data(forKey: "home"),
           let home = try? JSONDecoder().decode(Home.self, from: data),
           home.url.lastPathComponent == item.property {
            ReminderPlan.finish(item.day, for: home)
            do {
                _ = try await ReminderPlan.sync(home: home, ending: activity.id)
            } catch {
                var state = activity.content.state
                state.failed = true
                await activity.update(ActivityContent(state: state, staleDate: nil))
                return false
            }
        }
        await activity.end(nil, dismissalPolicy: .immediate)
        return true
    }
}
