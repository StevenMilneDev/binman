import SwiftUI
import ActivityKit

struct ContentView: View {
    let schedule: Schedule
    @State private var previewTaps = PreviewTaps()
    @State private var previewFailed = false
    private enum PreviewStatus { case idle, starting, scheduled }
    @State private var previewStatus = PreviewStatus.idle
    @Environment(\.scenePhase) private var phase
    @AppStorage("postcode") private var postcode = ""
    @State private var search: Council.Search?
    @State private var editing = false
    @State private var finding = false
    @State private var managing = false

    @State private var selectedActivity: Activity<Reminder>?

    var body: some View {
        Group {
            if let selectedActivity {
                ActivityDetail(activity: selectedActivity) {
                    self.selectedActivity = nil
                }
                .id(selectedActivity.id)
            } else {
                mainScreen
            }
        }
        .onOpenURL(perform: openActivity)
    }

    private func openActivity(_ url: URL) {
        guard let id = Reminder.activityID(from: url),
              let activity = Activity<Reminder>.activities.first(where: {
                  $0.id == id && ($0.activityState == .active || $0.activityState == .stale)
              }) else { return }
        editing = false
        managing = false
        selectedActivity = activity
    }

    private var mainScreen: some View {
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
                        Text("Choose your address to see collection dates and set up reminders. Your postcode and selection are saved on this device.")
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
                Button {
                    guard previewStatus != .starting, previewTaps.register() else { return }
                    previewStatus = .starting
                    Task {
                        do {
                            try await schedule.previewReminder(for: day)
                            previewStatus = .scheduled
                            AccessibilityNotification.Announcement("Preview scheduled. Switch apps to see the Dynamic Island.").post()
                        } catch {
                            previewStatus = .idle
                            previewFailed = true
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        summary
                        if previewStatus != .idle {
                            Label(previewStatus == .starting ? "Starting preview…" : "Preview scheduled. Switch apps to see the Dynamic Island.",
                                  systemImage: previewStatus == .starting ? "clock" : "checkmark.circle.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color(red: 0, green: 0.32, blue: 0.26), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: previewStatus) { _, new in new == .scheduled }
                .task(id: previewStatus) {
                    guard previewStatus == .scheduled else { return }
                    do { try await Task.sleep(for: .seconds(4)) } catch { return }
                    previewStatus = .idle
                }
                #if DEBUG
                .accessibilityHint("Shows a test Live Activity in two seconds without changing scheduled reminders.")
                #else
                .accessibilityHint("Activate seven times in a row to preview the Live Activity without changing reminders.")
                #endif
                .alert("Couldn’t show the test Live Activity", isPresented: $previewFailed) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Check that Live Activities are enabled for Binman and try again.")
                }
                .onDisappear { previewTaps = PreviewTaps() }
                .onChange(of: phase) { previewTaps = PreviewTaps() }
                .onChange(of: managing) { previewTaps = PreviewTaps() }
                .onChange(of: day) { previewTaps = PreviewTaps() }
            } else { Text("No upcoming dates saved. Pull down to refresh.") }
            Text(home.address + ", " + home.postcode)
            Button("Change address") { editing = true; postcode = home.postcode }
        }
        Section("Live Activity") {
            Button { managing = true } label: {
                HStack {
                    Image(systemName: "clock")
                    VStack(alignment: .leading, spacing: 4) {
                        if let entry = schedule.scheduled {
                            Text(entry.day.binNames).bold()
                            Text(entry.start, format: .dateTime.weekday().day().month().hour().minute())
                                .environment(\.timeZone, CollectionDay.uk.timeZone)
                        } else {
                            Text(schedule.remindersEnabled ? "No reminder scheduled" : "Set up reminders")
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
            }
            .accessibilityHint("Manage this reminder or change the default UK time.")
            .sheet(isPresented: $managing) {
                ReminderSettings(schedule: schedule)
                    .environment(\.timeZone, CollectionDay.uk.timeZone)
                    .presentationDetents([.medium, .large])
            }
            if let error = schedule.reminderError {
                Label(error, systemImage: "exclamationmark.triangle")
                Button("Retry reminders") { Task { await schedule.retry() } }
                Link("Binman settings", destination: URL(string: UIApplication.openSettingsURLString)!)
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

private struct ReminderSettings: View {
    let schedule: Schedule
    @Environment(\.dismiss) private var dismiss
    @State private var time: Date
    @State private var confirmingReset = false

    init(schedule: Schedule) {
        self.schedule = schedule
        let minutes = schedule.minutes
        _time = State(initialValue: CollectionDay.uk.date(bySettingHour: minutes / 60,
                                                          minute: minutes % 60, second: 0,
                                                          of: Date(timeIntervalSince1970: 0))!)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Default time", selection: $time, displayedComponents: .hourAndMinute)
                } footer: {
                    Text("UK time the day before collection. Saving updates pending and future reminders. Past times are skipped. Active and snoozed reminders keep their time.")
                }
                if let entry = schedule.scheduled {
                    Section {
                        Text(entry.day.bins)
                        Text(entry.start, format: .dateTime.weekday(.wide).day().month().hour().minute())
                        Button("Unschedule this reminder", role: .destructive) {
                            dismiss()
                            Task { await schedule.skip(entry) }
                        }
                    } footer: {
                        Text("Skip this collection and schedule the next one.")
                    }
                }
                if schedule.remindersEnabled {
                    Section {
                        Button("Unschedule all reminders", role: .destructive) {
                            confirmingReset = true
                        }
                        .confirmationDialog("Unschedule all reminders?", isPresented: $confirmingReset, titleVisibility: .visible) {
                            Button("Unschedule all reminders", role: .destructive) {
                                dismiss()
                                Task { await schedule.unscheduleAll() }
                            }
                        } message: {
                            Text("This ends all Live Activities and clears skipped dates. Your address, calendar and preferred time stay saved. Reminders stay off until you set them up again.")
                        }
                    }
                }
            }
            .navigationTitle("Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(schedule.remindersEnabled ? "Save" : "Enable reminders") {
                        let uk = CollectionDay.uk
                        let value = uk.component(.hour, from: time) * 60 + uk.component(.minute, from: time)
                        dismiss()
                        Task { await schedule.changeTime(value) }
                    }
                    .buttonStyle(.glassProminent)
                }
            }
        }
    }
}

struct PreviewTaps {
    #if DEBUG
    static let threshold = 1
    #else
    static let threshold = 7
    #endif

    private var lastTap: ContinuousClock.Instant?
    private var count = 0

    mutating func register(at now: ContinuousClock.Instant = .now, required: Int = Self.threshold) -> Bool {
        if let lastTap, now - lastTap > .seconds(2) { count = 0 }
        lastTap = now
        count += 1
        guard count == required else { return false }
        count = 0
        return true
    }
}
