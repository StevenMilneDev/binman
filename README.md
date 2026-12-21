# binman
Notifies you when you need to take your bin out

## Using Binman

Open `binman.xcodeproj` in Xcode, select your signing team for the binman target and run on an iPhone with iOS 17 or later. Enter a North Yorkshire postcode, select the property and allow notifications.

Binman saves the postcode, property and calendar locally. It sends the postcode and property identifier to [North Yorkshire Council](https://www.northyorks.gov.uk/bin-calendar/lookup) to look up collections. No separate notification server is needed.

The app schedules one local notification at 7 pm London time the evening before each collection, combining bins due on the same day. It queues up to 60 future reminders. A reminder whose time has already passed is skipped.

Opening the app or pulling down on the list refreshes the calendar. Binman also requests background refresh, which iOS schedules at its discretion. Open the app regularly and check the last refresh date, especially around bank holidays. If the council is unreachable, the app keeps the last successful calendar.

## Maintenance

Council.swift uses the website's Drupal form and calendar table. Changes to those may require updating the lookup or parser. Run the binmanTests target to check parsing and UK reminder timing without network access.
