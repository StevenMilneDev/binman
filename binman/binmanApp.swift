import SwiftUI
import BackgroundTasks
import UserNotifications

struct Home: Codable {
    let address: String
    let postcode: String
    let url: URL
    let days: [CollectionDay]
    let checked: Date
}

@MainActor @Observable
final class Schedule {
    static let taskID = "dev.smilne.binman.refresh"
    var home = UserDefaults.standard.data(forKey: "home").flatMap { try? JSONDecoder().decode(Home.self, from: $0) }
    var busy = false
    var message: String?
    var status = UNAuthorizationStatus.notDetermined
    var count = 0
    var reminderError: String?
    private let center = UNUserNotificationCenter.current()

    func planRefresh() {
        guard home != nil else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
        request.earliestBeginDate = Date.now.addingTimeInterval(12 * 3600)
        do { try BGTaskScheduler.shared.submit(request) }
        catch { message = "Open the app regularly to refresh dates. Background refresh is unavailable." }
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
        await schedule(ask: search != nil && home?.url.lastPathComponent == id)
    }

    func retry() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await schedule(ask: true)
    }

    private func reminderContent(for day: CollectionDay) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        let markers = day.colours.map(\.marker).joined()
        content.title = "\(markers) \(day.binNames) · Put out tonight"
        if let attachment = try? day.binAttachment() { content.attachments = [attachment] }
        content.body = "Tomorrow’s collection · \(day.bins)"
        content.sound = .default
        return content
    }

    #if DEBUG
    func previewReminder(for day: CollectionDay) async throws {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(identifier: "preview-\(UUID())",
                                            content: reminderContent(for: day), trigger: trigger)
        try await center.add(request)
    }
    #endif

    func schedule(ask: Bool) async {
        reminderError = nil
        do {
            status = await center.notificationSettings().authorizationStatus
            if ask && status == .notDetermined {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                status = await center.notificationSettings().authorizationStatus
                guard granted else { count = 0; return }
            }
            guard status == .authorized || status == .provisional, let home else { count = 0; return }
            let pending = await center.pendingNotificationRequests()
            let upcoming = home.days.filter { $0.reminder > .now }.prefix(60)
            let ids = upcoming.map { "bin-\(Int($0.date.timeIntervalSince1970))" }
            let obsolete = pending.map(\.identifier).filter { $0.hasPrefix("bin-") && !ids.contains($0) }
            if !obsolete.isEmpty { center.removePendingNotificationRequests(withIdentifiers: obsolete) }
            count = 0
            for (id, day) in zip(ids, upcoming) {
                let content = reminderContent(for: day)
                let parts = CollectionDay.uk.dateComponents([.year,.month,.day,.hour,.minute,.timeZone], from: day.reminder)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
                do {
                    try await center.add(request)
                } catch {
                    // After a simulator restart, permission can be ready before the notification service.
                    guard await center.notificationSettings().authorizationStatus == .authorized else { throw error }
                    try await Task.sleep(for: .seconds(1))
                    try await center.add(request)
                }
                count += 1
            }
        } catch {
            status = await center.notificationSettings().authorizationStatus
            count = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("bin-") }.count
            if status != .denied {
                #if targetEnvironment(simulator)
                reminderError = "iOS couldn’t save all reminders. If retrying fails, restart the simulator and reopen Binman."
                #else
                reminderError = "iOS couldn’t save all reminders. Check notification settings and try again."
                #endif
            }
            print("Binman notification error: \(error as NSError)")
        }
    }
}

final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@main
struct binmanApp: App {
    @State private var schedule = Schedule()
    private let alerts = Alerts()

    init() { UNUserNotificationCenter.current().delegate = alerts }

    var body: some Scene {
        WindowGroup { ContentView(schedule: schedule) }
            .backgroundTask(.appRefresh(Schedule.taskID)) {
                await schedule.planRefresh()
                await schedule.update()
            }
    }
}
