import SwiftUI
import UserNotifications

/// Do-not-disturb window for HockeyNow's own notifications (set in Settings → Alerts).
enum QuietHours {
    /// `start`/`end` are minutes after midnight. A window that crosses midnight (22:00 → 07:00) is supported.
    static func contains(minute: Int, start: Int, end: Int) -> Bool {
        if start == end { return false }
        return start < end ? (minute >= start && minute < end) : (minute >= start || minute < end)
    }

    static func isActive(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard hockeyNowBool("quiet_hours_enabled", default: false) else { return false }
        let defaults = UserDefaults.standard
        let start = (defaults.object(forKey: "quiet_hours_start") as? Int) ?? 22 * 60
        let end = (defaults.object(forKey: "quiet_hours_end") as? Int) ?? 7 * 60
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        return contains(minute: (parts.hour ?? 0) * 60 + (parts.minute ?? 0), start: start, end: end)
    }
}

enum ExtraAlertRules {
    /// "4:32" → 272, "45.3" → 45.3, nil/garbage → nil.
    static func secondsRemaining(from display: String?) -> Double? {
        guard let display, !display.isEmpty else { return nil }
        let parts = display.split(separator: ":")
        if parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1]) { return minutes * 60 + seconds }
        return Double(display)
    }

    /// One-goal (or tied) game in the last five minutes of the third period.
    static func isCloseLate(period: Int, margin: Int, secondsRemaining: Double?) -> Bool {
        guard period == 3, margin <= 1, let secondsRemaining else { return false }
        return secondsRemaining <= 300
    }
}

/// Power-play, empty-net and close-game alerts for favourite teams. Called from the live polling loop.
@MainActor
final class ExtraAlertTracker {
    private var lastPowerPlayTeamID: [String: String] = [:]
    private var emptyNetActive: Set<String> = []
    private var closeLateSent: Set<String> = []

    func process(_ games: [ESPNEvent], strengths: [String: GameStrength]) {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "notifications_enabled_toggle") else { return }
        let wantsPowerPlay = hockeyNowBool("powerplay_alerts_enabled", default: false)
        let wantsEmptyNet = hockeyNowBool("empty_net_alerts_enabled", default: false)
        let wantsCloseGame = hockeyNowBool("close_game_alerts_enabled", default: false)
        guard wantsPowerPlay || wantsEmptyNet || wantsCloseGame else { return }
        let favourites = hockeyNowFavouriteTeams()
        guard !favourites.isEmpty else { return }

        for game in games {
            guard let away = game.awayTeam, let home = game.homeTeam else { continue }
            let awayAbbr = away.team.threeLetterAbbreviation, homeAbbr = home.team.threeLetterAbbreviation
            guard game.abstractState == "Live" else {
                lastPowerPlayTeamID[game.id] = nil; emptyNetActive.remove(game.id)
                continue
            }
            guard favourites.contains(awayAbbr) || favourites.contains(homeAbbr) else { continue }
            if AlertProfiles.followedTeamsAllow(.goals, away: awayAbbr, home: homeAbbr) == false { continue }
            let url = URL(string: "https://www.espn.com/nhl/game/_/gameId/\(game.id)")
            let score = "\(awayAbbr) \(away.score) - \(home.score) \(homeAbbr)"

            if wantsPowerPlay {
                let current = game.powerPlayTeamID
                if let current, lastPowerPlayTeamID[game.id] != current {
                    let team = current == away.team.id ? awayAbbr : (current == home.team.id ? homeAbbr : nil)
                    if let team {
                        NotificationManager.post(title: "Power play: \(team)", body: score, identifier: "pp-\(game.id)-\(UUID().uuidString)", url: url)
                    }
                }
                lastPowerPlayTeamID[game.id] = current
            }

            if wantsEmptyNet {
                let pulled = strengths[game.id]?.emptyNetSide
                if let pulled, !emptyNetActive.contains(game.id) {
                    emptyNetActive.insert(game.id)
                    let team = pulled == .away ? awayAbbr : homeAbbr
                    NotificationManager.post(title: "Goalie pulled: \(team)", body: score, identifier: "en-\(game.id)-\(UUID().uuidString)", url: url)
                } else if pulled == nil {
                    emptyNetActive.remove(game.id)
                }
            }

            if wantsCloseGame, !closeLateSent.contains(game.id),
               let a = Int(away.score), let h = Int(home.score),
               ExtraAlertRules.isCloseLate(period: game.status.period ?? 1, margin: abs(a - h),
                                           secondsRemaining: ExtraAlertRules.secondsRemaining(from: game.status.displayClock)) {
                closeLateSent.insert(game.id)
                NotificationManager.post(title: "Tight finish", body: "\(score) · \(game.status.displayClock ?? "") left in the 3rd",
                                         identifier: "close-\(game.id)", url: url)
            }
        }
    }
}

struct ExtraAlertsSettingsSection: View {
    @AppStorage("powerplay_alerts_enabled") private var powerPlay = false
    @AppStorage("empty_net_alerts_enabled") private var emptyNet = false
    @AppStorage("close_game_alerts_enabled") private var closeGame = false
    @AppStorage("goal_clip_alerts_enabled") private var clipAlerts = false
    @AppStorage("quiet_hours_enabled") private var quietEnabled = false
    @AppStorage("quiet_hours_start") private var quietStart = 22 * 60
    @AppStorage("quiet_hours_end") private var quietEnd = 7 * 60

    private func hourBinding(_ minutes: Binding<Int>) -> Binding<Int> {
        Binding(get: { minutes.wrappedValue / 60 }, set: { minutes.wrappedValue = $0 * 60 })
    }

    private func hourPicker(_ binding: Binding<Int>) -> some View {
        Picker("", selection: hourBinding(binding)) {
            ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
        }.pickerStyle(.menu).labelsHidden().frame(width: 90)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                SettingsRow(label: "Power-play alerts") { Toggle("", isOn: $powerPlay).toggleStyle(.switch).labelsHidden() }
                caption("When a power play starts in a favourite team's game.")
            }
            VStack(alignment: .leading, spacing: 3) {
                SettingsRow(label: "Goalie-pulled alerts") { Toggle("", isOn: $emptyNet).toggleStyle(.switch).labelsHidden() }
                caption("When a favourite team's game goes to an empty net.")
            }
            VStack(alignment: .leading, spacing: 3) {
                SettingsRow(label: "Close-game alerts") { Toggle("", isOn: $closeGame).toggleStyle(.switch).labelsHidden() }
                caption("A one-goal or tied game with five minutes left in the 3rd.")
            }
            VStack(alignment: .leading, spacing: 3) {
                SettingsRow(label: "Highlight-ready alerts") { Toggle("", isOn: $clipAlerts).toggleStyle(.switch).labelsHidden() }
                caption("After a favourite team's goal, a second alert opens the NHL clip once it is posted.")
            }
            VStack(alignment: .leading, spacing: 3) {
                SettingsRow(label: "Quiet hours") { Toggle("", isOn: $quietEnabled).toggleStyle(.switch).labelsHidden() }
                if quietEnabled {
                    HStack(spacing: 8) {
                        Text("From").font(.system(size: 11, design: .monospaced))
                        hourPicker($quietStart)
                        Text("to").font(.system(size: 11, design: .monospaced))
                        hourPicker($quietEnd)
                    }
                }
                caption("Silences HockeyNow's alerts in this window. Scheduled game-day reminders are not affected.")
            }
        }
    }
}
