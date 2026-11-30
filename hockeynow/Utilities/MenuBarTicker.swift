import SwiftUI

/// Formats the live menu bar line, e.g. "EDM 2 - CGY 1 · 8:42 P2".
enum MenuBarTickerFormat {
    static func periodLabel(_ period: Int, isPlayoff: Bool) -> String {
        switch period {
        case ..<1: return "P1"
        case 1...3: return "P\(period)"
        case 4: return "OT"
        default: return isPlayoff ? "\(period - 3)OT" : "SO"
        }
    }

    static func suffix(period: Int?, clock: String?, isPlayoff: Bool) -> String {
        let label = periodLabel(period ?? 1, isPlayoff: isPlayoff)
        guard let clock, !clock.isEmpty else { return label }
        return "\(clock) \(label)"
    }

    /// Score line for a started game. The clock and period are appended only when "menu_bar_show_clock" is on and the game is live.
    static func line(for game: ESPNEvent, showClock: Bool = hockeyNowBool("menu_bar_show_clock", default: false)) -> String {
        guard let away = game.awayTeam, let home = game.homeTeam else { return "HockeyNow" }
        let base = "\(away.team.threeLetterAbbreviation) \(away.score) - \(home.score) \(home.team.threeLetterAbbreviation)"
        guard showClock, game.abstractState == "Live" else { return base }
        return base + " · " + suffix(period: game.status.period, clock: game.status.displayClock, isPlayoff: game.isPlayoffGame)
    }
}

/// Moves the menu bar between live games every few seconds when "menu_bar_auto_rotate" is on.
@MainActor
final class TickerAutoRotator {
    private var timer: Timer?

    init(fetcher: ESPNNHLFetcher) {
        timer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak fetcher] _ in
            MainActor.assumeIsolated {
                guard let fetcher, hockeyNowBool("menu_bar_auto_rotate", default: false) else { return }
                let live = fetcher.localFilteredGames.filter { $0.abstractState == "Live" }
                guard live.count > 1 else { return }
                let current = live.firstIndex { $0.id == fetcher.pinnedGameInstance?.id } ?? -1
                fetcher.pinnedGameInstance = live[(current + 1) % live.count]
                fetcher.updateStatusString()
            }
        }
    }

    deinit { timer?.invalidate() }
}

struct MenuBarTickerSettingsSection: View {
    @AppStorage("menu_bar_show_clock") private var showClock = false
    @AppStorage("menu_bar_auto_rotate") private var autoRotate = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                SettingsRow(label: "Menu bar: show clock") { Toggle("", isOn: $showClock).toggleStyle(.switch).labelsHidden() }
                Text("Live games read like \"EDM 2 - CGY 1 · 8:42 P2\".").font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
            }
            VStack(alignment: .leading, spacing: 3) {
                SettingsRow(label: "Menu bar: rotate live games") { Toggle("", isOn: $autoRotate).toggleStyle(.switch).labelsHidden() }
                Text("When several games are live, the menu bar moves between them every few seconds.").font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
            }
        }
    }
}
