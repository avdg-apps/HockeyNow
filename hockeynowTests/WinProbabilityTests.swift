import XCTest
@testable import hockeynow

@MainActor
final class WinProbabilityTests: XCTestCase {
    func testNormalizeSeriesConvertsPercentagesOnly() {
        XCTAssertEqual(normalizedWinProbability([55, 60, 80]), [0.55, 0.6, 0.8])
        XCTAssertEqual(normalizedWinProbability([0.4, 0.6]), [0.4, 0.6])
        XCTAssertEqual(normalizedWinProbability([Double]()), [])
    }

    func testNormalizeSingleValue() {
        XCTAssertEqual(normalizedWinProbability(75.0), 0.75, accuracy: 1e-12)
        XCTAssertEqual(normalizedWinProbability(0.5), 0.5, accuracy: 1e-12)
        XCTAssertEqual(normalizedWinProbability(1.0), 1.0, accuracy: 1e-12)
    }

    func testEvenTeamsTiedAtPuckDropAreFiftyFifty() {
        let p = WinProbabilityModel.homeWin(lead: 0, regulationSecondsLeft: 3600, pregameHome: 0.5)
        XCTAssertEqual(p, 0.5, accuracy: 1e-6)
    }

    func testLateLeadIsNearlyDecisive() {
        XCTAssertGreaterThan(WinProbabilityModel.homeWin(lead: 2, regulationSecondsLeft: 60, pregameHome: 0.5), 0.95)
        XCTAssertLessThan(WinProbabilityModel.homeWin(lead: -2, regulationSecondsLeft: 60, pregameHome: 0.5), 0.05)
    }

    func testProbabilityIsClampedAwayFromCertainty() {
        XCTAssertEqual(WinProbabilityModel.homeWin(lead: 5, regulationSecondsLeft: 10, pregameHome: 0.5), 0.995, accuracy: 1e-12)
        XCTAssertEqual(WinProbabilityModel.homeWin(lead: -5, regulationSecondsLeft: 10, pregameHome: 0.5), 0.005, accuracy: 1e-12)
    }

    func testProbabilityRisesWithLead() {
        let values = (-2...2).map { WinProbabilityModel.homeWin(lead: $0, regulationSecondsLeft: 1200, pregameHome: 0.5) }
        for (a, b) in zip(values, values.dropFirst()) { XCTAssertLessThan(a, b) }
    }

    func testLeadMattersMoreAsTimeRunsOut() {
        let early = WinProbabilityModel.homeWin(lead: 1, regulationSecondsLeft: 3000, pregameHome: 0.5)
        let late = WinProbabilityModel.homeWin(lead: 1, regulationSecondsLeft: 300, pregameHome: 0.5)
        XCTAssertGreaterThan(late, early)
    }

    func testStrongerPregameTeamIsFavoured() {
        let favourite = WinProbabilityModel.homeWin(lead: 0, regulationSecondsLeft: 3600, pregameHome: 0.65)
        let underdog = WinProbabilityModel.homeWin(lead: 0, regulationSecondsLeft: 3600, pregameHome: 0.35)
        XCTAssertGreaterThan(favourite, 0.5)
        XCTAssertLessThan(underdog, 0.5)
    }

    func testNegativeTimeBehavesLikeZero() {
        XCTAssertEqual(WinProbabilityModel.homeWin(lead: 1, regulationSecondsLeft: -5, pregameHome: 0.5), 0.995, accuracy: 1e-12)
        XCTAssertEqual(WinProbabilityModel.homeWin(lead: 0, regulationSecondsLeft: -5, pregameHome: 0.5), 0.5, accuracy: 1e-9)
    }

    func testPregameForEvenTeamsIsHomeIceAdvantageOnly() {
        let p = WinProbabilityModel.pregameHome(homePointsPct: 0.5, awayPointsPct: 0.5)
        XCTAssertEqual(p, 0.53, accuracy: 1e-9)
    }

    func testPregameFavoursBetterRecordAndIsClamped() {
        XCTAssertGreaterThan(WinProbabilityModel.pregameHome(homePointsPct: 0.7, awayPointsPct: 0.5), 0.53)
        XCTAssertLessThan(WinProbabilityModel.pregameHome(homePointsPct: 0.4, awayPointsPct: 0.6), 0.5)
        XCTAssertEqual(WinProbabilityModel.pregameHome(homePointsPct: 0.99, awayPointsPct: 0.01), 0.95, accuracy: 1e-12)
        XCTAssertGreaterThanOrEqual(WinProbabilityModel.pregameHome(homePointsPct: 0.01, awayPointsPct: 0.99), 0.05)
    }

    func testRecentFormAndGoalDifferenceMoveThePregameNumber() {
        let base = WinProbabilityModel.pregameHome(homePointsPct: 0.5, awayPointsPct: 0.5)
        let hot = WinProbabilityModel.pregameHome(homePointsPct: 0.5, awayPointsPct: 0.5, homeRecentPointsPct: 0.9, awayRecentPointsPct: 0.3,
                                                  homeGoalDiffPerGame: 1.0, awayGoalDiffPerGame: -1.0)
        XCTAssertGreaterThan(hot, base)
    }
}
