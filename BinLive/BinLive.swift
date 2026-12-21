import ActivityKit
import SwiftUI
import WidgetKit

@main
struct BinLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: Reminder.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                Text(context.attributes.day.binNames).font(.headline)
                BinLabel(day: context.attributes.day).font(.subheadline)
                Actions(context: context)
            }.padding().activityBackgroundTint(.white).foregroundStyle(.black)
                .widgetURL(Reminder.activityURL(id: context.activityID))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.day.binNames).bold()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack {
                        BinLabel(day: context.attributes.day).font(.caption)
                        Actions(context: context)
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
    let context: ActivityViewContext<Reminder>
    var body: some View {
        if context.state.failed { Text("Couldn’t schedule. Retry or open Binman.").font(.caption) }
        HStack {
            if context.attributes.canDelay {
                Button(intent: BinAction(id: context.activityID, later: true)) {
                    Label("Later", systemImage: "clock").frame(maxWidth: .infinity)
                }.tint(Color(red: 0.25, green: 0.27, blue: 0.65))
            }
            Button(intent: BinAction(id: context.activityID, later: false)) {
                Label("Done", systemImage: "checkmark").frame(maxWidth: .infinity)
            }.tint(Color(red: 0, green: 0.32, blue: 0.26))
        }
        .buttonStyle(.borderedProminent)
        .foregroundStyle(.white)
        .fontWeight(.semibold)
    }
}
