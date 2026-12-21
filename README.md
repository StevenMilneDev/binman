# binman
Notifies you when you need to take your bin out

## Using Binman

Open `binman.xcodeproj` in Xcode, select your signing team for the binman target and run on an iPhone with iOS 26 or later. Enter a North Yorkshire postcode, select the property, then tap **Set up reminders** to choose a time and enable Live Activities.

Binman saves the postcode, property and calendar locally. It sends the postcode and property identifier to [North Yorkshire Council](https://www.northyorks.gov.uk/bin-calendar/lookup) to look up collections. No separate notification server is needed.

Binman schedules one Live Activity at a time, initially at 7 pm UK time the evening before collection. Tap the reminder in the Live Activity section to save a different default UK time or unschedule that collection. Unscheduling skips that date and queues the next eligible collection. Times that have already passed are skipped. Active and snoozed reminders keep their existing time.

Choose **Unschedule all reminders** in the reminder settings to end current and pending activities and clear skipped dates for this address. The address, calendar and preferred time stay saved. Reminders stay off until you enable them again.

Done uses the saved council calendar to queue the next reminder. Swiping away an activity or letting it expire does not run Done. Reopen Binman to recover if that happens, and periodically to refresh the calendar. On a device, iOS can also refresh cached dates in the background. Simulator builds skip background refresh. The first foreground refresh removes older local notifications and surplus pending activities.

## Siri and Shortcuts

Once you’ve selected an address, try “Siri, ask Binman which bin is next” or “Siri, ask Binman which bin goes out tonight”. You can also run **Next bin collection** and **Tomorrow’s bins** in Shortcuts. Both return text and spoken dialogue using the last saved council calendar and UK dates. The next collection includes today. Tonight’s question checks tomorrow only. Open Binman to refresh the calendar if dates may have changed.

When a reminder is active, say “Siri, tell Binman I’ve taken the bin out” or “Siri, tell Binman let’s take the bin out later”. Siri leaves pending reminders alone. If only a preview is running, either action ends the preview. If multiple activities are running, use the buttons on the one you want.

To omit the app name, create two personal shortcuts in Shortcuts. Add Binman’s **Mark bin as taken out** action to one and name it **I’ve taken the bin out**. Add **Snooze bin reminder** to the other and name it **Let’s take the bin out later**. Ask Siri to run either by name.

## Reminder actions

Later starts a new Live Activity three hours after tapping, capped at midnight. Tap Later again for 7 am on collection day, then again for 9 am. Elapsed times are skipped. The 9 am activity offers only Done. Done ends the current activity and schedules the next eligible collection.

Tap the next collection once in Debug or seven times in succession in Release to schedule a preview two seconds ahead. A gap of more than two seconds between taps resets the count. Both actions end the preview without scheduling a follow-up.

## Maintenance

Council.swift uses the website's Drupal form and calendar table. Run binmanTests to check parsing, bin colours and UK reminder timing. The app and BinLive widget extension share the ActivityKit attributes and LiveActivityIntent in Shared.
