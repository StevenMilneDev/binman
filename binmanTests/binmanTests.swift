import Testing
import Foundation
@testable import binman

@MainActor struct BinTests {
    @Test func binColours() throws {
        let day = CollectionDay(date: .now, bins: "Household waste, Glass, cans, plastic and cartons, Paper, card and cardboard")
        #expect(day.colours == [.black, .blue, .brown])
        #expect(day.compactBinName == "Black +2")
        #expect(CollectionDay(date: .now, bins: "Paper, card and cardboard").compactBinName == "Brown")
        #expect(CollectionDay(date: .now, bins: "Garden waste").compactBinName == "Bins")
        #expect(CollectionDay(date: .now, bins: "Garden waste").colours == [.unknown])
    }
    @Test func multipleBinsAndSummerTime() throws {
        let html = "<tr><td>29 March 2027</td><td>Monday</td><td><i></i>Waste<br>Recycling &amp; glass<br></td></tr>"
        let days = Council.parse(html + html)
        #expect(days.count == 1)
        let day = try #require(days.first)
        #expect(day.bins == "Waste, Recycling & glass")
        #expect(day.reminder.ISO8601Format() == "2027-03-28T18:00:00Z")
    }
}

extension BinTests {
    @Test func laterSequence() throws {
        let midnight = try Date("2027-03-28T00:00:00Z", strategy: .iso8601)
        let day = CollectionDay(date: midnight, bins: "Household waste")
        func reminder(_ stage: Reminder.Stage) -> Reminder {
            Reminder(day: day, property: "123", stage: stage)
        }
        let evening = reminder(.evening)
        let night = try #require(evening.next(at: day.reminder))
        #expect(night.stage == .night)
        #expect(night.date == midnight.addingTimeInterval(-7200))
        #expect(evening.next(at: midnight.addingTimeInterval(-1800))?.date == midnight)
        let seven = try #require(reminder(.night).next(at: midnight))
        #expect(seven.stage == .seven)
        #expect(seven.date.ISO8601Format() == "2027-03-28T06:00:00Z")
        #expect(reminder(.night).next(at: night.date)?.date == seven.date)
        let nine = try #require(reminder(.seven).next(at: seven.date))
        #expect(nine.date.ISO8601Format() == "2027-03-28T08:00:00Z")
        #expect(nine.stage == .nine)
        #expect(reminder(.nine).next(at: nine.date) == nil)
        #expect(evening.next(at: nine.date) == nil)
        for stage in [Reminder.Stage.evening, .night, .seven, .nine] {
            let item = reminder(stage)
            #expect(item.canDelay == (stage != .nine))
        }
    }
}

extension BinTests {
    @Test func oneReminderAtCustomUKTime() throws {
        let first = CollectionDay(date: try Date("2027-06-07T23:00:00Z", strategy: .iso8601), bins: "Household waste")
        let second = CollectionDay(date: first.date.addingTimeInterval(7 * 86400), bins: "Paper")
        let now = first.date.addingTimeInterval(-86400)
        func planned(after date: Date) -> ReminderPlan.Entry? {
            ReminderPlan.next(days: [first, second], after: date, now: now, minutes: 20 * 60 + 15)
        }
        #expect(planned(after: .distantPast)?.start.ISO8601Format() == "2027-06-07T19:15:00Z")
        #expect(planned(after: first.date)?.day == second)
        #expect(planned(after: second.date) == nil)
        #expect(ReminderPlan.next(days: [first, second], after: .distantPast, now: first.date,
                                  minutes: 0)?.day == second)
    }
}

extension BinTests {
    @Test func resetKeepsHomeAndStaysOff() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let home = Home(address: "Test", postcode: "Test", url: Council.lookup, days: [], checked: .now)
        let data = try JSONEncoder().encode(home)
        ReminderPlan.initializePreference(in: defaults)
        #expect(defaults.bool(forKey: "remindersEnabled") == false)
        defaults.set(data, forKey: "home")
        defaults.removeObject(forKey: "remindersEnabled")
        ReminderPlan.initializePreference(in: defaults)
        #expect(defaults.bool(forKey: "remindersEnabled"))
        defaults.set(1230, forKey: "reminderMinutes")
        defaults.set(Date.now, forKey: "finished-lookup")
        ReminderPlan.reset(for: home, in: defaults)
        ReminderPlan.initializePreference(in: defaults)
        #expect(!defaults.bool(forKey: "remindersEnabled"))
        #expect(defaults.data(forKey: "home") == data)
        #expect(defaults.integer(forKey: "reminderMinutes") == 1230)
        #expect(defaults.object(forKey: "finished-lookup") == nil)
    }
}

extension BinTests {
    @Test func activityLinksIdentifyOneReminder() {
        for id in ["preview-123", "real-456"] {
            #expect(Reminder.activityID(from: Reminder.activityURL(id: id)) == id)
        }
        #expect(Reminder.activityID(from: URL(string: "binman://activity")!) == nil)
        #expect(Reminder.activityID(from: URL(string: "binman://reminder/123")!) == nil)
        #expect(Reminder.activityID(from: URL(string: "https://activity/123")!) == nil)
    }
}

extension BinTests {
    @Test func consecutivePreviewTaps() {
        var taps = PreviewTaps()
        let start = ContinuousClock.now
        let partial = (1...6).map { _ in taps.register(at: start, required: 7) }
        #expect(!partial.contains(true))
        let restart = start.advanced(by: .seconds(3))
        let sequence = (1...8).map { _ in taps.register(at: restart, required: 7) }
        #expect(sequence == [false, false, false, false, false, false, true, false])
    }
}

extension BinTests {
    @Test func spokenAnswersUseUKCalendarDays() throws {
        // The spring clock change makes this UK day 23 hours long.
        let today = try Date("2027-03-28T00:00:00Z", strategy: .iso8601)
        let tomorrow = try Date("2027-03-28T23:00:00Z", strategy: .iso8601)
        let waste = CollectionDay(date: today, bins: "Household waste")
        let paper = CollectionDay(date: tomorrow, bins: "Paper, card and cardboard")
        let days = [waste, paper]
        #expect(CollectionQuestion.next.answer(days: days, now: today).contains("black bin"))
        #expect(CollectionQuestion.tomorrow.answer(days: days, now: today) == "The brown bin is due tomorrow for paper, card and cardboard.")
        #expect(CollectionQuestion.next.answer(days: days, now: tomorrow).contains("today"))
        #expect(CollectionQuestion.tomorrow.answer(days: days, now: tomorrow).contains("refresh"))
        #expect(CollectionQuestion.next.answer(days: nil, now: today).contains("address"))
        #expect(CollectionQuestion.tomorrow.answer(days: [], now: today).contains("refresh"))
        let earlier = today.addingTimeInterval(-2 * 86400)
        #expect(CollectionQuestion.tomorrow.answer(days: days, now: earlier) == "There’s no collection tomorrow. The next one is Sunday 28 March.")
        #expect(CollectionQuestion.next.answer(days: days, now: earlier).contains("Sunday 28 March"))
    }
}

extension BinTests {
    @Test func spokenReminderActions() throws {
        let midnight = try Date("2027-01-05T00:00:00Z", strategy: .iso8601)
        let day = CollectionDay(date: midnight, bins: "Household waste")
        let evening = Reminder(day: day, property: "123", stage: .evening)
        let last = Reminder(day: day, property: "123", stage: .nine)
        let preview = Reminder(day: day, property: "", stage: .evening, preview: true)
        let later = SpokenReminderAction.later
        let done = SpokenReminderAction.done
        #expect(later.decision(for: evening, property: "123", now: day.reminder) == .snooze(midnight.addingTimeInterval(-7200)))
        #expect(later.decision(for: last, property: "123", now: midnight) == .tooLate)
        #expect(done.decision(for: last, property: "123", now: midnight) == .complete)
        for action in [later, done] {
            #expect(action.decision(for: preview, property: nil, now: midnight) == .preview)
            #expect(action.decision(for: evening, property: "456", now: midnight) == .unavailable)
            #expect(action.decision(for: evening, property: nil, now: midnight) == .unavailable)
        }
    }
}
