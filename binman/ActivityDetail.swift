import ActivityKit
import SwiftUI

struct ActivityDetail: View {
    let activity: Activity<Reminder>
    let close: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var working = false
    @State private var failed = false

    private var day: CollectionDay { activity.attributes.day }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 30) {
                    HStack(spacing: 8) {
                        ForEach(day.colours, id: \.self) { colour in
                            Image(systemName: "trash.fill")
                                .resizable().scaledToFit()
                                .foregroundStyle(Color(uiColor: colour.tint))
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: 300, maxHeight: 200)
                    .background(.white, in: RoundedRectangle(cornerRadius: 32))
                    .accessibilityHidden(true)

                    VStack(spacing: 8) {
                        Text(day.binNames).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                        Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide))
                            .environment(\.timeZone, CollectionDay.uk.timeZone)
                            .font(.title2)
                        Text(day.bins).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)

                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                    layout {
                        if activity.attributes.canDelay {
                            action("Later", icon: "clock", later: true)
                                .tint(Color(red: 0.25, green: 0.27, blue: 0.65))
                        }
                        action("Done", icon: "checkmark", later: false)
                            .tint(Color(red: 0, green: 0.32, blue: 0.26))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: 440)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark", action: close)
                        .labelStyle(.iconOnly)
                }
            }
            .disabled(working)
            .alert("Couldn’t schedule the reminder", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Try again or close this screen to check your reminder settings.")
            }
        }
    }

    private func action(_ title: LocalizedStringKey, icon: String, later: Bool) -> some View {
        Button {
            guard !working else { return }
            working = true
            Task {
                if await Reminder.respond(to: activity, later: later) {
                    close()
                } else {
                    working = false
                    failed = true
                }
            }
        } label: {
            Label(title, systemImage: icon)
                .font(.headline).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 28)
        }
    }
}
