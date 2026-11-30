import SwiftUI

/// Suggests which of the day's games to watch. Tap to open it.
struct GameOfTheNightCard: View {
    @ObservedObject var fetcher: ESPNNHLFetcher
    let games: [ESPNEvent]
    let onOpen: (ESPNEvent) -> Void
    @State private var table: [ComputedStandingEntry] = []
    @AppStorage("game_of_the_night_enabled") private var enabled = true

    var body: some View {
        Group {
            let ranked = GameOfTheNight.rank(games, standings: table, pregameHome: fetcher.pregameHomeWin)
            if enabled, games.count >= 2, let top = ranked.first,
               let away = top.game.awayTeam?.team.threeLetterAbbreviation, let home = top.game.homeTeam?.team.threeLetterAbbreviation {
                Button { onOpen(top.game) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "star.fill").foregroundColor(.amber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("GAME OF THE NIGHT").font(.system(size: 8, weight: .black, design: .monospaced)).foregroundColor(.secondary)
                            Text("\(away) @ \(home)").font(.system(size: 13, weight: .black, design: .monospaced))
                            if !top.reasons.isEmpty {
                                Text(top.reasons.joined(separator: " · ")).font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        if top.game.abstractState == "Live" {
                            Text("LIVE").font(.system(size: 9, weight: .black, design: .monospaced)).foregroundColor(.red)
                        } else if let start = top.game.systemCalendarDate {
                            Text(hockeyNowClockString(for: start, zone: fetcher.targetZone)).font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
                        }
                    }
                    .padding(10)
                    .background(Color.amber.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Game of the night: \(away) at \(home). \(top.reasons.joined(separator: ", "))")
            }
        }
        .task(id: fetcher.seasonGames.count) {
            table = fetcher.standings(for: fetcher.seasonGames).flatMap(\.entries)
        }
    }
}
