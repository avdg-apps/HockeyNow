import Foundation

/// Rest days before a game. (Team form and head-to-head already live in `TeamInsights.swift`.)
enum MatchupContext {
    /// NHL schedule days are Eastern-time days.
    static var scheduleCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        return calendar
    }

    private static func involves(_ team: String, _ game: ESPNEvent) -> Bool {
        game.awayTeam?.team.threeLetterAbbreviation == team || game.homeTeam?.team.threeLetterAbbreviation == team
    }

    /// Full days off since `team`'s previous finished game before `date` (0 = played the day before, i.e. a back-to-back).
    /// nil when no earlier game is known.
    static func restDays(for team: String, before date: Date, in games: [ESPNEvent], calendar: Calendar = scheduleCalendar) -> Int? {
        let previous = games
            .compactMap { game -> Date? in
                guard game.abstractState == "Final", involves(team, game), let when = game.systemCalendarDate, when < date else { return nil }
                return when
            }
            .max()
        guard let previous else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: previous), to: calendar.startOfDay(for: date)).day ?? 0
        return max(days - 1, 0)
    }

    static func restText(_ days: Int?) -> String? {
        guard let days else { return nil }
        switch days {
        case 0: return "Back-to-back"
        case 1: return "1 day rest"
        default: return "\(days) days rest"
        }
    }
}
