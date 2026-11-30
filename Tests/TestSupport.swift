import XCTest
@testable import hockeynow

/// Builds an `ESPNEvent` the same way the app does: by decoding ESPN-shaped JSON.
@MainActor
func makeEvent(id: String = "1", date: String = "2026-11-24T00:00Z", state: String = "pre", period: Int = 0,
               clock: String = "20:00", detail: String = "7:00 PM", away: String = "EDM", awayScore: Int = 0,
               home: String = "CGY", homeScore: Int = 0, seasonType: Int = 2) -> ESPNEvent {
    func competitor(_ abbreviation: String, _ side: String, _ score: Int, _ teamID: String) -> String {
        """
        {"homeAway":"\(side)","score":"\(score)","team":{"id":"\(teamID)","abbreviation":"\(abbreviation)","displayName":"\(abbreviation) Club"}}
        """
    }
    let json = """
    {"id":"\(id)","date":"\(date)","name":"\(away) at \(home)",
     "status":{"clock":0,"displayClock":"\(clock)","period":\(period),"type":{"name":"STATUS","detail":"\(detail)","state":"\(state)"}},
     "competitions":[{"competitors":[\(competitor(away, "away", awayScore, "A-\(away)")),\(competitor(home, "home", homeScore, "H-\(home)"))]}],
     "season":{"type":\(seasonType)}}
    """
    return try! JSONDecoder().decode(ESPNEvent.self, from: Data(json.utf8))
}

@MainActor
func makeTeam(_ abbreviation: String, wins: Int = 0, losses: Int = 0, otLosses: Int = 0,
              regulationWins: Int = 0, overtimeWins: Int = 0, goalsFor: Int = 0, goalsAgainst: Int = 0) -> ComputedStandingEntry {
    var entry = ComputedStandingEntry(teamAbbreviation: abbreviation, teamDisplayName: abbreviation, teamLogo: nil)
    entry.wins = wins; entry.losses = losses; entry.otLosses = otLosses
    entry.regulationWins = regulationWins; entry.overtimeWins = overtimeWins
    entry.goalsFor = goalsFor; entry.goalsAgainst = goalsAgainst
    return entry
}
