import SwiftUI
import ActivityKit
import BackgroundTasks
import UserNotifications

@MainActor @Observable
final class Schedule {
    static let taskID = "dev.smilne.binman.refresh"
    var home = UserDefaults.standard.data(forKey: "home").flatMap { try? JSONDecoder().decode(Home.self, from: $0) }
    var busy = false
    var message: String?
    var scheduled: ReminderPlan.Entry?
    var minutes = ReminderPlan.minutes
    var reminderError: String?


    private(set) var remindersEnabled: Bool

    init() {
        ReminderPlan.initializePreference()
        remindersEnabled = ReminderPlan.enabled
    }

    func unscheduleAll() async {
        guard let home else { return }
        ReminderPlan.reset(for: home)
        remindersEnabled = false
        scheduled = nil
        reminderError = nil
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        for activity in Activity<Reminder>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    func planRefresh() {
        #if !targetEnvironment(simulator)
        guard home != nil else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
        request.earliestBeginDate = Date.now.addingTimeInterval(12 * 3600)
        do { try BGTaskScheduler.shared.submit(request) }
        catch {
            message = "Background refresh couldn’t be scheduled. Open Binman to refresh collection dates."
            print("Background refresh: \(error)")
        }
        #endif
    }

    func update(search: Council.Search? = nil, id: String? = nil) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = nil
        do {
            let url: URL, address: String, postcode: String
            if let search, let id, let label = search.addresses[id] {
                url = try await Council.resolve(search, id: id)
                address = label
                postcode = search.postcode
            } else if let home {
                (url, address, postcode) = (home.url, home.address, home.postcode)
            } else { return }
            let days = try await Council.dates(url)
            let updated = Home(address: address, postcode: postcode, url: url, days: days, checked: .now)
            UserDefaults.standard.set(try JSONEncoder().encode(updated), forKey: "home")
            home = updated
            planRefresh()
        } catch { message = error.localizedDescription }
        if UIApplication.shared.applicationState == .active { await reconcile() }
    }

    func retry() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await reconcile()
    }

    func previewReminder(for day: CollectionDay) async throws {
        for activity in Activity<Reminder>.activities where activity.attributes.preview {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        try Reminder(day: day, property: "", stage: .evening, preview: true)
            .schedule(at: .now.addingTimeInterval(2))
    }

    private func reconcile() async {
        guard let home else { return }
        // Retire the previous version’s local reminders, including pending snoozes.
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter {
            $0.hasPrefix("bin-") || $0.hasPrefix("snooze-") || $0.hasPrefix("preview-")
        }
        if !old.isEmpty { center.removePendingNotificationRequests(withIdentifiers: old) }
        reminderError = nil
        scheduled = nil
        guard remindersEnabled else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            reminderError = "Enable Live Activities for Binman in Settings."
            return
        }
        do {
            scheduled = try await ReminderPlan.sync(home: home)
        } catch {
            reminderError = "Couldn’t schedule the next Live Activity. Try again."
            print("ActivityKit: \(error)")
        }
    }

    func changeTime(_ value: Int) async {
        ReminderPlan.enabled = true
        remindersEnabled = true
        minutes = value
        ReminderPlan.minutes = value
        await retry()
    }

    func skip(_ entry: ReminderPlan.Entry) async {
        guard let home, scheduled == entry else { return }
        ReminderPlan.finish(entry.day, for: home)
        await retry()
    }
}

@main
struct binmanApp: App {
    @State private var schedule = Schedule()
    var body: some Scene {
        WindowGroup { ContentView(schedule: schedule) }
            .backgroundTask(.appRefresh(Schedule.taskID)) {
                await schedule.planRefresh()
                await schedule.update()
            }
    }
}
