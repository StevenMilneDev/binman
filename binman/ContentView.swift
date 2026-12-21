import SwiftUI
import UserNotifications

struct ContentView: View {
    let schedule: Schedule
    #if DEBUG
    @State private var previewFailed = false
    #endif
    @Environment(\.scenePhase) private var phase
    @AppStorage("postcode") private var postcode = ""
    @State private var search: Council.Search?
    @State private var editing = false
    @State private var finding = false

    var body: some View {
        NavigationStack {
            List {
                if finding || schedule.busy { ProgressView("Checking council website…") }
                if let error = schedule.message {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                }
                if let home = schedule.home, !editing {
                    calendar(home).environment(\.timeZone, CollectionDay.uk.timeZone)
                } else {
                    Section {
                        TextField("Postcode", text: $postcode)
                            .textContentType(.postalCode)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .onChange(of: postcode) { search = nil }
                            .onSubmit { find() }
                        Button("Find address", systemImage: "magnifyingglass") { find() }
                        if schedule.home != nil {
                            Button("Cancel", role: .cancel) { editing = false; search = nil }
                        }
                    } header: { Text("North Yorkshire") } footer: {
                        Text("Choose your address to get a reminder at 7 pm the evening before collection. Your postcode and selection are saved on this device.")
                    }
                    if let search {
                        Section("Select your address") {
                            ForEach(search.addresses.keys.sorted {
                                search.addresses[$0]!.localizedStandardCompare(search.addresses[$1]!) == .orderedAscending
                            }, id: \.self) { id in
                                Button(search.addresses[id]!) {
                                    Task {
                                        await schedule.update(search: search, id: id)
                                        if schedule.home?.url.lastPathComponent == id {
                                            editing = false
                                            self.search = nil
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Link("North Yorkshire Council calendar", destination: schedule.home?.url ?? Council.lookup)
            }
            .disabled(finding || schedule.busy)
            .navigationTitle("Bin day")
            .refreshable { if !editing { await schedule.update() } }
            .task(id: phase) {
                if phase == .active && !editing && schedule.home != nil { await schedule.update() }
            }
        }
    }

    private func find() {
        guard !finding else { return }
        finding = true
        search = nil
        schedule.message = nil
        Task {
            defer { finding = false }
            do { search = try await Council.search(postcode) }
            catch { schedule.message = error.localizedDescription }
        }
    }

    @ViewBuilder private func calendar(_ home: Home) -> some View {
        let days = home.days.filter { $0.date >= CollectionDay.uk.startOfDay(for: .now) }
        Section("Next collection") {
            if let day = days.first {
                let summary = VStack(alignment: .leading, spacing: 8) {
                    BinLabel(day: day).font(.title2.bold())
                    Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide))
                }.padding(.vertical, 6)
                #if DEBUG
                Button {
                    Task {
                        do { try await schedule.previewReminder(for: day) }
                        catch { previewFailed = true }
                    }
                } label: {
                    summary.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows a test notification in five seconds without changing scheduled reminders.")
                .alert("Couldn’t show the test notification", isPresented: $previewFailed) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Check that notifications are enabled for Binman and try again.")
                }
                #else
                summary
                #endif
            } else { Text("No upcoming dates saved. Pull down to refresh.") }
            Text(home.address + ", " + home.postcode)
            Button("Change address") { editing = true; postcode = home.postcode }
        }
        Section("Evening reminders") {
            if schedule.status == .denied {
                Link("Enable notifications in Settings", destination: URL(string: UIApplication.openNotificationSettingsURLString)!)
            } else if schedule.status == .notDetermined {
                Button("Enable reminders") { Task { await schedule.retry() } }
            } else {
                Label("\(schedule.count) scheduled for 7 pm UK time", systemImage: "bell.fill")
            }
            if let error = schedule.reminderError {
                Label(error, systemImage: "exclamationmark.triangle")
                Button("Retry reminders") { Task { await schedule.retry() } }
                Link("Notification settings", destination: URL(string: UIApplication.openNotificationSettingsURLString)!)
            }
            Text("Last checked \(home.checked.formatted()). Open the app regularly to pick up changes and new dates.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        Section("Later collections") {
            ForEach(days.dropFirst()) { day in
                VStack(alignment: .leading) {
                    BinLabel(day: day).bold()
                    Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide))
                }
            }
        }
    }
}
