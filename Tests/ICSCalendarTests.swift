import XCTest
@testable import hockeynow

@MainActor
final class ICSCalendarTests: XCTestCase {
    func testEscapeHandlesSpecialCharacters() {
        XCTAssertEqual(ICSCalendar.escape("a,b;c\\d\ne"), "a\\,b\\;c\\\\d\\ne")
    }

    func testFoldKeepsLinesUnder76OctetsAndRoundTrips() {
        let text = "SUMMARY:" + String(repeating: "Hockey 🏒 ", count: 30)
        let folded = ICSCalendar.fold(text)
        for line in folded.components(separatedBy: "\r\n") { XCTAssertLessThanOrEqual(line.utf8.count, 75) }
        XCTAssertEqual(folded.replacingOccurrences(of: "\r\n ", with: ""), text)
    }

    func testShortLinesAreNotFolded() {
        XCTAssertEqual(ICSCalendar.fold("SUMMARY:EDM @ CGY"), "SUMMARY:EDM @ CGY")
    }

    func testCalendarContainsOneEventPerGameWithTimesAndReminder() {
        let game = makeEvent(id: "42", date: "2026-11-24T00:00Z")
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let text = ICSCalendar.make(games: [game], calendarName: "EDM schedule", reminderMinutes: 30, now: now)
        XCTAssertTrue(text.hasPrefix("BEGIN:VCALENDAR\r\n"))
        XCTAssertTrue(text.hasSuffix("END:VCALENDAR\r\n"))
        XCTAssertEqual(text.components(separatedBy: "BEGIN:VEVENT").count - 1, 1)
        XCTAssertTrue(text.contains("UID:game-42@hockeynow"))
        XCTAssertTrue(text.contains("DTSTART:20261124T000000Z"))
        XCTAssertTrue(text.contains("DTEND:20261124T030000Z"))
        XCTAssertTrue(text.contains("SUMMARY:EDM @ CGY"))
        XCTAssertTrue(text.contains("TRIGGER:-PT30M"))
    }

    func testNoAlarmWhenReminderIsOff() {
        let text = ICSCalendar.make(games: [makeEvent()], calendarName: "x", reminderMinutes: nil)
        XCTAssertFalse(text.contains("VALARM"))
    }

    func testPlayoffAndPreseasonGamesAreLabelled() {
        let playoff = ICSCalendar.make(games: [makeEvent(seasonType: 3)], calendarName: "x", reminderMinutes: nil)
        XCTAssertTrue(playoff.contains("SUMMARY:EDM @ CGY (Playoffs)"))
        let preseason = ICSCalendar.make(games: [makeEvent(seasonType: 1)], calendarName: "x", reminderMinutes: nil)
        XCTAssertTrue(preseason.contains("(Preseason)"))
    }

    func testGamesWithoutAReadableDateAreSkipped() {
        let broken = makeEvent(date: "not a date")
        let text = ICSCalendar.make(games: [broken], calendarName: "x", reminderMinutes: nil)
        XCTAssertFalse(text.contains("BEGIN:VEVENT"))
    }

    func testUpcomingGamesFiltersByTeamStateAndFutureAndDeduplicates() {
        let now = ISO8601DateFormatter().date(from: "2026-11-24T12:00:00Z")!
        let future = makeEvent(id: "1", date: "2026-11-25T00:00Z")
        let duplicate = makeEvent(id: "1", date: "2026-11-25T00:00Z")
        let past = makeEvent(id: "2", date: "2026-11-20T00:00Z")
        let otherTeams = makeEvent(id: "3", date: "2026-11-26T00:00Z", away: "BOS", home: "TOR")
        let finalGame = makeEvent(id: "4", date: "2026-11-27T00:00Z", state: "post", period: 3, detail: "Final")
        let result = ScheduleExporter.upcomingGames(for: ["EDM"], from: [duplicate, future, past, otherTeams, finalGame], now: now)
        XCTAssertEqual(result.map(\.id), ["1"])
    }
}
