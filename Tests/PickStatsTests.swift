import XCTest
@testable import hockeynow

@MainActor
final class PickStatsTests: XCTestCase {
    private func pick(_ team: String, _ day: Int) -> GamePick {
        GamePick(gameID: "g\(day)", pick: team, away: "AAA", home: "BBB", date: Date(timeIntervalSince1970: Double(day) * 86_400))
    }

    private func graded(_ results: [(String, Bool)]) -> [(pick: GamePick, correct: Bool)] {
        results.enumerated().map { (pick: pick($0.element.0, $0.offset), correct: $0.element.1) }
    }

    func testEmptyHistory() {
        let stats = PickStatsBuilder.make(from: [])
        XCTAssertEqual(stats.total, 0)
        XCTAssertEqual(stats.percentage, 0)
        XCTAssertEqual(stats.streakText, "—")
        XCTAssertTrue(stats.byTeam.isEmpty)
    }

    func testRecordStreaksAndAccuracy() {
        let stats = PickStatsBuilder.make(from: graded([("EDM", true), ("EDM", true), ("CGY", false), ("EDM", true),
                                                         ("VAN", true), ("VAN", true), ("EDM", false)]))
        XCTAssertEqual(stats.total, 7)
        XCTAssertEqual(stats.correct, 5)
        XCTAssertEqual(stats.recordText, "5-2")
        XCTAssertEqual(stats.percentage, 71)
        XCTAssertEqual(stats.currentStreak, -1)
        XCTAssertEqual(stats.streakText, "L1")
        XCTAssertEqual(stats.bestWinStreak, 3)
        XCTAssertEqual(stats.worstLossStreak, 1)
        XCTAssertEqual(stats.byTeam.map(\.team), ["EDM", "VAN", "CGY"])
        XCTAssertEqual(stats.byTeam[0].correct, 3)
        XCTAssertEqual(stats.byTeam[0].picks, 4)
        XCTAssertEqual(stats.byTeam[0].percentage, 75)
        XCTAssertEqual(stats.byTeam[1].percentage, 100)
    }

    func testWinningStreakAtTheEnd() {
        let stats = PickStatsBuilder.make(from: graded([("A", false), ("A", true), ("A", true)]))
        XCTAssertEqual(stats.currentStreak, 2)
        XCTAssertEqual(stats.streakText, "W2")
    }

    func testLongestLossStreakIsRemembered() {
        let stats = PickStatsBuilder.make(from: graded([("A", false), ("A", false), ("A", false), ("A", true)]))
        XCTAssertEqual(stats.worstLossStreak, 3)
        XCTAssertEqual(stats.currentStreak, 1)
    }

    func testShareTextMentionsRecordAndBestTeams() {
        let stats = PickStatsBuilder.make(from: graded([("EDM", true), ("EDM", true), ("EDM", true), ("EDM", false), ("VAN", true)]))
        XCTAssertTrue(stats.shareText.contains("4-1 (80%)"))
        XCTAssertTrue(stats.shareText.contains("EDM 3/4"))
        XCTAssertFalse(stats.shareText.contains("VAN"))   // fewer than three picks
    }
}
