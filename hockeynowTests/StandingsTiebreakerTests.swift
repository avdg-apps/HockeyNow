import XCTest
@testable import hockeynow

@MainActor
final class StandingsTiebreakerTests: XCTestCase {
    private func order(_ entries: [ComputedStandingEntry]) -> [String] { rankStandings(entries).map(\.teamAbbreviation) }

    func testMorePointsRankFirst() {
        XCTAssertEqual(order([makeTeam("BBB", wins: 8), makeTeam("AAA", wins: 10)]), ["AAA", "BBB"])
    }

    func testFewerGamesPlayedBeatsRegulationWinsWhenPointsAreEqual() {
        let fewerGames = makeTeam("AAA", wins: 5, regulationWins: 1, overtimeWins: 4)                  // 10 pts, 5 GP
        let moreGames = makeTeam("BBB", wins: 4, otLosses: 2, regulationWins: 4)                       // 10 pts, 6 GP
        XCTAssertEqual(order([moreGames, fewerGames]), ["AAA", "BBB"])
    }

    func testRegulationWinsBreakTheTie() {
        let a = makeTeam("AAA", wins: 4, losses: 2, regulationWins: 4)
        let b = makeTeam("BBB", wins: 4, losses: 2, regulationWins: 3, overtimeWins: 1)
        XCTAssertEqual(order([b, a]), ["AAA", "BBB"])
    }

    func testRegulationPlusOvertimeWinsBreakTheNextTie() {
        let a = makeTeam("AAA", wins: 4, losses: 2, regulationWins: 2, overtimeWins: 2)
        let b = makeTeam("BBB", wins: 4, losses: 2, regulationWins: 2, overtimeWins: 1)                // one shootout win
        XCTAssertEqual(order([b, a]), ["AAA", "BBB"])
    }

    func testTotalWinsBreakTheNextTie() {
        let a = makeTeam("AAA", wins: 5, losses: 1, regulationWins: 2, overtimeWins: 1)                // 10 pts, 6 GP
        let b = makeTeam("BBB", wins: 4, otLosses: 2, regulationWins: 2, overtimeWins: 1)              // 10 pts, 6 GP
        XCTAssertEqual(order([b, a]), ["AAA", "BBB"])
    }

    func testHeadToHeadPointsComeBeforeGoalDifference() {
        var a = makeTeam("AAA", wins: 4, losses: 2, regulationWins: 4, goalsFor: 10, goalsAgainst: 12)  // GD -2
        let b = makeTeam("BBB", wins: 4, losses: 2, regulationWins: 4, goalsFor: 14, goalsAgainst: 8)   // GD +6
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        a.meetings["BBB"] = [HeadToHeadGame(date: day, hostAbbreviation: "AAA", pointsFor: 2, pointsAgainst: 0),
                             HeadToHeadGame(date: day.addingTimeInterval(86_400), hostAbbreviation: "BBB", pointsFor: 2, pointsAgainst: 0)]
        XCTAssertEqual(order([b, a]), ["AAA", "BBB"])
    }

    func testGoalDifferenceThenGoalsForThenName() {
        let better = makeTeam("BBB", wins: 4, losses: 2, regulationWins: 4, goalsFor: 15, goalsAgainst: 12)
        let worse = makeTeam("AAA", wins: 4, losses: 2, regulationWins: 4, goalsFor: 13, goalsAgainst: 12)
        XCTAssertEqual(order([worse, better]), ["BBB", "AAA"])

        let moreGoals = makeTeam("BBB", wins: 4, losses: 2, regulationWins: 4, goalsFor: 20, goalsAgainst: 17)
        let fewerGoals = makeTeam("AAA", wins: 4, losses: 2, regulationWins: 4, goalsFor: 10, goalsAgainst: 7)
        XCTAssertEqual(order([fewerGoals, moreGoals]), ["BBB", "AAA"])

        let x = makeTeam("BBB", wins: 4, losses: 2, regulationWins: 4, goalsFor: 10, goalsAgainst: 7)
        let y = makeTeam("AAA", wins: 4, losses: 2, regulationWins: 4, goalsFor: 10, goalsAgainst: 7)
        XCTAssertEqual(order([x, y]), ["AAA", "BBB"])
    }

    func testRankLabelsMarkTiesWithT() {
        let leader = makeTeam("AAA", wins: 10)
        let tiedOne = makeTeam("BBB", wins: 4, losses: 2, regulationWins: 4, goalsFor: 10, goalsAgainst: 7)
        let tiedTwo = makeTeam("CCC", wins: 4, losses: 2, regulationWins: 4, goalsFor: 10, goalsAgainst: 7)
        let ranked = rankStandings([tiedTwo, leader, tiedOne])
        XCTAssertEqual(standingRankLabel(at: 0, in: ranked), "1")
        XCTAssertEqual(standingRankLabel(at: 1, in: ranked), "T2")
        XCTAssertEqual(standingRankLabel(at: 2, in: ranked), "T2")
        XCTAssertEqual(standingRankLabel(at: 9, in: ranked), "")
    }

    func testWildCardViewTakesTopThreePerDivisionThenPoolsTheRest() {
        func division(_ name: String, _ teams: [String]) -> StandingGroup {
            StandingGroup(title: "Eastern - \(name)", entries: teams.enumerated().map { makeTeam($0.element, wins: 20 - $0.offset) })
        }
        let groups = [division("Atlantic", ["BOS", "TOR", "FLA", "TBL"]), division("Metropolitan", ["CAR", "NJD", "NYR", "WSH"])]
        let result = standingGroups(for: .wildCard, from: groups)
        XCTAssertEqual(result.map(\.title), ["Eastern - Atlantic (Top 3)", "Eastern - Metropolitan (Top 3)", "Eastern - Wild Card"])
        XCTAssertEqual(result[0].entries.map(\.teamAbbreviation), ["BOS", "TOR", "FLA"])
        XCTAssertEqual(Set(result[2].entries.map(\.teamAbbreviation)), ["TBL", "WSH"])
        XCTAssertEqual(result[2].wildCardSlots, 2)
    }

    func testConferenceViewSplitsEastAndWest() {
        let groups = [StandingGroup(title: "x", entries: [makeTeam("BOS", wins: 5), makeTeam("EDM", wins: 6), makeTeam("TOR", wins: 7)])]
        let result = standingGroups(for: .conference, from: groups)
        XCTAssertEqual(result.map(\.title), ["Eastern Conference", "Western Conference"])
        XCTAssertEqual(result[0].entries.map(\.teamAbbreviation), ["TOR", "BOS"])
        XCTAssertEqual(result[1].entries.map(\.teamAbbreviation), ["EDM"])
    }
}
