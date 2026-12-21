import ActivityKit
import SwiftUI
import WidgetKit

@main
struct BinLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: Reminder.self) { context in
            ActivityCard(context: context)
                .widgetURL(Reminder.activityURL(id: context.activityID))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.day.binNames).bold()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack {
                        BinLabel(day: context.attributes.day).font(.caption)
                        Actions(activityID: context.activityID, canDelay: context.attributes.canDelay, failed: context.state.failed)
                    }
                }
            } compactLeading: {
                Icon(day: context.attributes.day)
            } compactTrailing: {
                Text(context.attributes.day.compactBinName)
                    .font(.caption.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityHidden(true)
            } minimal: {
                Icon(day: context.attributes.day)
            }
            .widgetURL(Reminder.activityURL(id: context.activityID))
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct ActivityCard: View {
    @Environment(\.activityFamily) private var family
    let context: ActivityViewContext<Reminder>

    var body: some View {
        if family == .small {
            WatchCard(reminder: context.attributes, activityID: context.activityID, failed: context.state.failed)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(context.attributes.day.binNames).font(.headline)
                BinLabel(day: context.attributes.day).font(.subheadline)
                Actions(activityID: context.activityID, canDelay: context.attributes.canDelay, failed: context.state.failed)
            }.padding().activityBackgroundTint(.white).foregroundStyle(.black)
        }
    }
}

private struct WatchCard: View {
    let reminder: Reminder
    let activityID: String
    let failed: Bool

    var body: some View {
        let day = reminder.day
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                ForEach(day.colours, id: \.self) { colour in
                    Image(systemName: "trash.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(uiColor: colour.tint))
                        .frame(width: 22, height: 22)
                        .background(.white, in: Circle())
                }
                Text(day.colours.count == 1 ? day.binNames : day.compactBinName)
                    .bold()
                Spacer(minLength: 0)
                if failed {
                    Text("Retry").bold()
                } else {
                    Text(day.date, format: .dateTime.day().month(.abbreviated))
                        .environment(\.timeZone, CollectionDay.uk.timeZone)
                }
            }
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(day.binNames), \(day.bins)")
            .accessibilityValue(failed ? "Couldn’t schedule. Retry." :
                day.date.formatted(Date.FormatStyle(date: .long, time: .omitted, timeZone: CollectionDay.uk.timeZone)))

            Actions(activityID: activityID, canDelay: reminder.canDelay, compact: true)
                .labelStyle(.titleOnly)
                .controlSize(.small)
                .font(.caption)
        }
        .padding(.horizontal, 6)
    }
}

private struct Icon: View {
    let day: CollectionDay
    var body: some View {
        Image(systemName: "trash.fill")
            .foregroundStyle(Color(uiColor: day.colours[0].tint))
            .padding(3).background(.white, in: Circle())
            .accessibilityLabel(day.binNames)
    }
}

private struct Actions: View {
    let activityID: String
    let canDelay: Bool
    var failed = false
    var compact = false
    var body: some View {
        if failed { Text("Couldn’t schedule. Retry or open Binman.").font(.caption) }
        HStack(spacing: compact ? 5 : 8) {
            if canDelay {
                Button(intent: BinAction(id: activityID, later: true)) {
                    Label("Later", systemImage: "clock").frame(maxWidth: .infinity)
                }.tint(Color(red: 0.25, green: 0.27, blue: 0.65))
            }
            Button(intent: BinAction(id: activityID, later: false)) {
                Label("Done", systemImage: "checkmark").frame(maxWidth: .infinity)
            }.tint(Color(red: 0, green: 0.32, blue: 0.26))
        }
        .buttonStyle(.borderedProminent)
        .foregroundStyle(.white)
        .fontWeight(.semibold)
    }
}

#Preview("Watch · Smart Stack", traits: .sizeThatFitsLayout) {
    let day = CollectionDay(date: .now, bins: "Paper, card and cardboard")
    VStack(spacing: 12) {
        ForEach([Reminder.Stage.evening, .nine], id: \.rawValue) { stage in
            WatchCard(reminder: Reminder(day: day, property: "", stage: stage, preview: true),
                      activityID: "preview", failed: false)
                .frame(width: 170, height: 68)
                .background(.gray.opacity(0.25), in: RoundedRectangle(cornerRadius: 18))
        }
    }
    .padding()
    .preferredColorScheme(.dark)
}
