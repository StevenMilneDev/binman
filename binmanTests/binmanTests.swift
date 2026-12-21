import UserNotifications
import Testing
import Foundation
@testable import binman

@MainActor struct BinTests {
    @Test func binColours() throws {
        let day = CollectionDay(date: .now, bins: "Household waste, Glass, cans, plastic and cartons, Paper, card and cardboard")
        #expect(day.colours == [.black, .blue, .brown])
        #expect(CollectionDay(date: .now, bins: "Garden waste").colours == [.unknown])
        let attachment = try day.binAttachment()
        defer { try? FileManager.default.removeItem(at: attachment.url) }
        #expect(attachment.type == "public.png")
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
