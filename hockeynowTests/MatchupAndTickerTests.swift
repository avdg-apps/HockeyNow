import XCTest
@testable import hockeynow

@MainActor
final class MatchupAndTickerTests: XCTestCase {
    private func finished(_ id: String, _ date: String, away: String = "EDM", home: String = "VAN") -> ESPNEvent {
        makeEvent(id: id, date: date, state: "post", period: 3, detail: "Final", away: away, awayScore: 3, home: home, homeScore: 2)
    }

    // Eastern-time days: 2026-11-21T00:00Z is the evening of Nov 20.
    func testBackToBackHasZeroRestDays() {
        let target = ISO8601DateFormatter().date(from: "2026-11-22T00:00:00Z")!   // evening of Nov 21
        XCTAssertEqual(MatchupContext.restDays(for: "EDM", before: target, in: [finished("1", "2026-11-21T00:00Z")]), 0)
    }

    func testOneDayOfRest() {
        let target = ISO8601DateFormatter().date(from: "2026-11-23T00:00:00Z")!   // evening of Nov 22
        XCTAssertEqual(MatchupContext.restDays(for: "EDM", before: target, in: [finished("1", "2026-11-21T00:00Z")]), 1)
    }

    func testOnlyFinishedEarlierGamesOfThatTeamCount() {
        let target = ISO8601DateFormatter().date(from: "2026-11-25T00:00:00Z")!
        let games = [finished("1", "2026-11-21T00:00Z"),
                     finished("2", "2026-11-24T00:00Z", away: "BOS", home: "TOR"),          // other teams
                     makeEvent(id: "3", date: "2026-11-23T00:00Z"),                        // not played yet
                     finished("4", "2026-11-26T00:00Z")]                                      // after the target
        XCTAssertEqual(MatchupContext.restDays(for: "EDM", before: target, in: games), 3)
        XCTAssertNil(MatchupContext.restDays(for: "MTL", before: target, in: games))
    }

    func testRestText() {
        XCTAssertEqual(MatchupContext.restText(0), "Back-to-back")
        XCTAssertEqual(MatchupContext.restText(1), "1 day rest")
        XCTAssertEqual(MatchupContext.restText(3), "3 days rest")
        XCTAssertNil(MatchupContext.restText(nil))
    }

    func testPeriodLabels() {
        XCTAssertEqual(MenuBarTickerFormat.periodLabel(1, isPlayoff: false), "P1")
        XCTAssertEqual(MenuBarTickerFormat.periodLabel(3, isPlayoff: false), "P3")
        XCTAssertEqual(MenuBarTickerFormat.periodLabel(4, isPlayoff: false), "OT")
        XCTAssertEqual(MenuBarTickerFormat.periodLabel(5, isPlayoff: false), "SO")
        XCTAssertEqual(MenuBarTickerFormat.periodLabel(5, isPlayoff: true), "2OT")
    }

    func testLiveLineWithAndWithoutClock() {
        let live = makeEvent(state: "in", period: 2, clock: "8:42", away: "EDM", awayScore: 2, home: "CGY", homeScore: 1)
        XCTAssertEqual(MenuBarTickerFormat.line(for: live, showClock: false), "EDM 2 - CGY 1")
        XCTAssertEqual(MenuBarTickerFormat.line(for: live, showClock: true), "EDM 2 - CGY 1 · 8:42 P2")
    }

    func testClockIsOnlyAddedForLiveGames() {
        let done = makeEvent(state: "post", period: 3, away: "EDM", awayScore: 4, home: "CGY", homeScore: 1)
        XCTAssertEqual(MenuBarTickerFormat.line(for: done, showClock: true), "EDM 4 - CGY 1")
    }
}
