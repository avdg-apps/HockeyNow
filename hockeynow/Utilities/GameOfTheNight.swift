import Foundation

struct GameOfTheNightEntry: Identifiable {
    let game: ESPNEvent
    let score: Double
    let reasons: [String]
    var id: String { game.id }
}

/// Ranks today's unfinished games by how worth watching they look. No betting data is used.
///
/// Inputs are all things the app already has: standings, the pre-game win probability, and the live score.
/// "Star power" is approximated by team quality (points percentage); the app has no per-player ratings.
enum GameOfTheNight {
    static func pointsPercentage(_ entry: ComputedStandingEntry) -> Double? {
        entry.gamesPlayed > 0 ? Double(entry.points) / Double(entry.gamesPlayed * 2) : nil
    }

    private static func division(of abbreviation: String) -> String? {
        nhlDivisionOrder.first { $0.teams.contains(abbreviation) }.map { "\($0.conference)-\($0.division)" }
    }

    static func rank(_ games: [ESPNEvent], standings: [ComputedStandingEntry], pregameHome: [String: Double]) -> [GameOfTheNightEntry] {
        let table = Dictionary(standings.map { ($0.teamAbbreviation, $0) }, uniquingKeysWith: { first, _ in first })
        let entries = games.compactMap { game -> GameOfTheNightEntry? in
            guard game.abstractState != "Final", let away = game.awayTeam, let home = game.homeTeam else { return nil }
            let awayAbbr = away.team.threeLetterAbbreviation, homeAbbr = home.team.threeLetterAbbreviation
            let awayPct = table[awayAbbr].flatMap { pointsPercentage($0) }, homePct = table[homeAbbr].flatMap { pointsPercentage($0) }

            // Closeness: pre-game win probability near 50%, falling back to the points-percentage gap.
            var closeness = 0.5
            if let p = pregameHome[game.id] { closeness = 1 - min(abs(normalizedWinProbability(p) - 0.5) * 2, 1) }
            else if let a = awayPct, let h = homePct { closeness = 1 - min(abs(a - h) * 2, 1) }

            // Quality: how good the two teams are (0.40 pts% → 0, 0.65 pts% → 1).
            var quality = 0.5
            if let a = awayPct, let h = homePct { quality = min(max(((a + h) / 2 - 0.40) / 0.25, 0), 1) }

            // Stakes: teams near the playoff bubble matter most; rivalries and playoff games add to it.
            var stakes = 0.4
            let rivalry = division(of: awayAbbr) != nil && division(of: awayAbbr) == division(of: homeAbbr)
            if let a = awayPct, let h = homePct {
                stakes = [a, h].map { 1 - min(abs($0 - 0.58) / 0.2, 1) }.reduce(0, +) / 2
            }
            if rivalry { stakes += 0.2 }
            if game.isPlayoffGame { stakes += 0.3 }
            stakes = min(stakes, 1)

            var bonus = 0.0
            var lateClose = false
            if game.abstractState == "Live", let a = Int(away.score), let h = Int(home.score) {
                let margin = abs(a - h)
                if (game.status.period ?? 1) >= 3 && margin <= 1 { bonus += 0.25; lateClose = true }
                else if margin >= 4 { bonus -= 0.3 }
            }

            var reasons: [String] = []
            if game.isPlayoffGame { reasons.append("Playoff game") }
            if lateClose { reasons.append("One-goal game late") }
            if closeness >= 0.8 { reasons.append("Evenly matched") }
            if quality >= 0.7 { reasons.append("Two strong teams") }
            if rivalry { reasons.append("Division rivals") }
            if stakes >= 0.7 && !rivalry { reasons.append("Playoff-race stakes") }

            return GameOfTheNightEntry(game: game, score: 0.35 * closeness + 0.30 * stakes + 0.25 * quality + bonus,
                                       reasons: Array(reasons.prefix(3)))
        }
        return entries.sorted {
            if abs($0.score - $1.score) > 0.000_001 { return $0.score > $1.score }
            return ($0.game.systemCalendarDate ?? .distantFuture) < ($1.game.systemCalendarDate ?? .distantFuture)
        }
    }
}
