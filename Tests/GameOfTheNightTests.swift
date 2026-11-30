import XCTest
@testable import hockeynow

@MainActor
final class GameOfTheNightTests: XCTestCase {
    private func standings() -> [ComputedStandingEntry] {
        [makeTeam("EDM", wins: 12, losses: 8, otLosses: 0, goalsFor: 70, goalsAgainst: 60),   // 24/40 = .60
         makeTeam("CGY", wins: 11, losses: 8, otLosses: 1, goalsFor: 65, goalsAgainst: 60),
         makeTeam("BOS", wins: 15, losses: 5),                                                 // .75
         makeTeam("SJS", wins: 5, losses: 15),                                                 // .25
         makeTeam("VAN", wins: 12, losses: 8), makeTeam("SEA", wins: 12, losses: 8)]
    }

    func testEvenStrongRivalsOutrankAMismatch() {
        let rivals = makeEvent(id: "g1", away: "EDM", home: "CGY")
        let mismatch = makeEvent(id: "g2", away: "BOS", home: "SJS")
        let ranked = GameOfTheNight.rank([mismatch, rivals], standings: standings(), pregameHome: ["g1": 0.52, "g2": 0.25])
        XCTAssertEqual(ranked.map(\.id), ["g1", "g2"])
        XCTAssertTrue(ranked[0].reasons.contains("Evenly matched"))
        XCTAssertTrue(ranked[0].reasons.contains("Division rivals"))
        XCTAssertGreaterThan(ranked[0].score, ranked[1].score)
    }

    func testFinishedGamesAreExcluded() {
        let finished = makeEvent(id: "f", state: "post", period: 3, detail: "Final", awayScore: 3, homeScore: 2)
        XCTAssertTrue(GameOfTheNight.rank([finished], standings: standings(), pregameHome: [:]).isEmpty)
    }

    func testOneGoalGameInTheThirdGetsABoost() {
        let tight = makeEvent(id: "tight", state: "in", period: 3, away: "EDM", awayScore: 2, home: "CGY", homeScore: 1)
        let quiet = makeEvent(id: "quiet", away: "VAN", home: "SEA")
        let ranked = GameOfTheNight.rank([quiet, tight], standings: standings(), pregameHome: ["tight": 0.5, "quiet": 0.5])
        XCTAssertEqual(ranked.first?.id, "tight")
        XCTAssertTrue(ranked.first?.reasons.contains("One-goal game late") ?? false)
    }

    func testBlowoutsDropDownTheList() {
        let blowout = makeEvent(id: "blowout", state: "in", period: 2, away: "EDM", awayScore: 6, home: "CGY", homeScore: 1)
        let quiet = makeEvent(id: "quiet", away: "VAN", home: "SEA")
        let ranked = GameOfTheNight.rank([blowout, quiet], standings: standings(), pregameHome: ["blowout": 0.5, "quiet": 0.5])
        XCTAssertEqual(ranked.first?.id, "quiet")
    }

    func testWorksWithoutStandingsOrProbabilities() {
        let ranked = GameOfTheNight.rank([makeEvent(id: "a"), makeEvent(id: "b", date: "2026-11-24T03:00Z")], standings: [], pregameHome: [:])
        XCTAssertEqual(ranked.count, 2)
        XCTAssertEqual(ranked.map(\.id), ["a", "b"])   // equal scores: earlier start first
    }

    func testPlayoffGamesAreFlagged() {
        let ranked = GameOfTheNight.rank([makeEvent(id: "p", seasonType: 3)], standings: standings(), pregameHome: [:])
        XCTAssertTrue(ranked.first?.reasons.contains("Playoff game") ?? false)
    }

    func testPointsPercentage() {
        XCTAssertEqual(GameOfTheNight.pointsPercentage(makeTeam("EDM", wins: 12, losses: 8)) ?? 0, 0.6, accuracy: 1e-9)
        XCTAssertNil(GameOfTheNight.pointsPercentage(makeTeam("EDM")))
    }
}
