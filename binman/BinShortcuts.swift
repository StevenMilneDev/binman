import ActivityKit
import AppIntents
import Foundation

nonisolated enum CollectionQuestion {
    case next, tomorrow

    func answer() -> String {
        let home = UserDefaults.standard.data(forKey: "home").flatMap {
            try? JSONDecoder().decode(Home.self, from: $0)
        }
        return answer(days: home?.days, now: .now)
    }

    func answer(days: [CollectionDay]?, now: Date) -> String {
        guard let days else {
            return "Open Binman and choose your address first."
        }
        let uk = CollectionDay.uk
        let today = uk.startOfDay(for: now)
        let tomorrow = uk.date(byAdding: .day, value: 1, to: today)!
        let target = self == .tomorrow ? tomorrow : today
        guard let day = days.first(where: { $0.date >= target }) else {
            return "I don’t have up-to-date collection dates. Open Binman to refresh the calendar."
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = uk.timeZone
        formatter.dateFormat = "EEEE d MMMM"
        let date = formatter.string(from: day.date)
        if self == .tomorrow && day.date != tomorrow {
            return "There’s no collection tomorrow. The next one is \(date)."
        }
        let when = day.date == today ? "today" : day.date == tomorrow ? "tomorrow" : "on \(date)"
        let colours = day.colours
        guard colours != [.unknown] else {
            return "The collection \(when) is for \(day.bins)."
        }
        let names = colours.map { $0.label.lowercased() }.formatted(.list(type: .and, width: .standard).locale(Locale(identifier: "en_GB")))
        let verb = colours.count == 1 ? "is" : "are"
        return "The \(names) \(verb) due \(when) for \(day.bins.lowercased())."
    }
}

struct NextCollectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Next bin collection"
    static let description = IntentDescription("Find out which bins are due next and when.")

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let answer = CollectionQuestion.next.answer()
        return .result(value: answer, dialog: "\(answer)")
    }
}

struct TomorrowBinsIntent: AppIntent {
    static let title: LocalizedStringResource = "Tomorrow’s bins"
    static let description = IntentDescription("Check whether any bins need to go out tonight.")

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let answer = CollectionQuestion.tomorrow.answer()
        return .result(value: answer, dialog: "\(answer)")
    }
}

enum SpokenReminderAction {
    case done, later

    enum Decision: Equatable {
        case preview, complete, snooze(Date), tooLate, unavailable
    }

    func decision(for reminder: Reminder, property: String?, now: Date) -> Decision {
        if reminder.preview { return .preview }
        guard reminder.property == property else { return .unavailable }
        if self == .done { return .complete }
        guard let next = reminder.next(at: now) else { return .tooLate }
        return .snooze(next.date)
    }

    @MainActor
    func run() async -> String {
        let active = Activity<Reminder>.activities.filter {
            $0.activityState == .active || $0.activityState == .stale
        }
        guard let activity = active.first else { return "There’s no active bin reminder." }
        guard active.count == 1 else {
            return "There’s more than one activity. Use the buttons on the one you want."
        }
        ReminderPlan.initializePreference()
        let home = UserDefaults.standard.data(forKey: "home").flatMap {
            try? JSONDecoder().decode(Home.self, from: $0)
        }
        let now = Date.now
        let property = ReminderPlan.enabled ? home?.url.lastPathComponent : nil
        let reply: String
        switch decision(for: activity.attributes, property: property, now: now) {
        case .unavailable:
            return "There’s no active reminder for your saved address."
        case .tooLate:
            return "There’s no later reminder available for this collection."
        case .preview:
            reply = "I’ve closed the preview. Your reminders haven’t changed."
        case .complete:
            reply = "Done. I’ve ended this bin reminder."
        case .snooze(let date):
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_GB")
            formatter.timeZone = CollectionDay.uk.timeZone
            formatter.dateFormat = "EEEE 'at' h:mm a"
            reply = "I’ll remind you again on \(formatter.string(from: date))."
        }
        guard await Reminder.respond(to: activity, later: self == .later, now: now) else {
            return "I couldn’t schedule the reminder. Please check Binman."
        }
        return reply
    }
}

struct FinishBinIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Mark bin as taken out"
    static let description = IntentDescription("End the active reminder and schedule the next collection.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply = await SpokenReminderAction.done.run()
        return .result(dialog: "\(reply)")
    }
}

struct SnoozeBinIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Snooze bin reminder"
    static let description = IntentDescription("Delay the active reminder until the next available time.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply = await SpokenReminderAction.later.run()
        return .result(dialog: "\(reply)")
    }
}

struct BinShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextCollectionIntent(), phrases: [
            "When is my next collection with \(.applicationName)",
            "Ask \(.applicationName) which bin is next",
            "Ask \(.applicationName) when my next bin collection is",
            "Next collection with \(.applicationName)"
        ], shortTitle: "Next bin collection", systemImageName: "calendar")

        AppShortcut(intent: TomorrowBinsIntent(), phrases: [
            "Ask \(.applicationName) which bin goes out tonight",
            "Ask \(.applicationName) which bins are due tomorrow",
            "What bins are collected tomorrow with \(.applicationName)",
            "Tomorrow’s bins with \(.applicationName)"
        ], shortTitle: "Tomorrow’s bins", systemImageName: "trash")

        AppShortcut(intent: FinishBinIntent(), phrases: [
            "Tell \(.applicationName) I've taken the bin out",
            "Tell \(.applicationName) the bins are out",
            "Mark the bin as taken out in \(.applicationName)"
        ], shortTitle: "Mark bin as taken out", systemImageName: "checkmark.circle")

        AppShortcut(intent: SnoozeBinIntent(), phrases: [
            "Tell \(.applicationName) let's take the bin out later",
            "Ask \(.applicationName) to remind me later",
            "Snooze my bin reminder with \(.applicationName)"
        ], shortTitle: "Snooze bin reminder", systemImageName: "clock")
    }
}
