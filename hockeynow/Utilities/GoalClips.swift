import SwiftUI

nonisolated struct GoalClip: Identifiable, Equatable {
    let id: String
    let period: Int
    let time: String
    let scorer: String
    let team: String
    let score: String
    let url: URL

    var periodLabel: String {
        switch period {
        case 1...3: return "P\(period)"
        case 4: return "OT"
        default: return "SO"
        }
    }
}

/// Parses the NHL game-centre "landing" JSON. Written defensively: any goal without a shareable clip link is skipped.
nonisolated enum GoalClipParser {
    static func text(_ value: Any?) -> String? {
        if let string = value as? String { return string.isEmpty ? nil : string }
        if let dictionary = value as? [String: Any] { return text(dictionary["default"]) }
        return nil
    }

    static func parse(_ root: [String: Any]) -> [GoalClip] {
        guard let summary = root["summary"] as? [String: Any], let periods = summary["scoring"] as? [[String: Any]] else { return [] }
        var clips: [GoalClip] = []
        for period in periods {
            let number = ((period["periodDescriptor"] as? [String: Any])?["number"] as? Int) ?? 0
            for (index, goal) in ((period["goals"] as? [[String: Any]]) ?? []).enumerated() {
                guard let link = text(goal["highlightClipSharingUrl"]), let url = URL(string: link), url.scheme == "https" else { continue }
                let time = text(goal["timeInPeriod"]) ?? ""
                let scorer = text(goal["name"])
                    ?? [text(goal["firstName"]), text(goal["lastName"])].compactMap { $0 }.joined(separator: " ")
                let away = goal["awayScore"] as? Int ?? 0, home = goal["homeScore"] as? Int ?? 0
                clips.append(GoalClip(id: "\(number)-\(index)-\(time)", period: number, time: time, scorer: scorer,
                                      team: text(goal["teamAbbrev"]) ?? "", score: "\(away)–\(home)", url: url))
            }
        }
        return clips
    }
}

actor GoalClipService {
    static let shared = GoalClipService()
    private var cache: [String: (fetched: Date, clips: [GoalClip])] = [:]

    func clips(espnGameID: String, awayAbbr: String, homeAbbr: String, start: Date?, maxAge: TimeInterval = 30) async -> [GoalClip] {
        if let hit = cache[espnGameID], Date().timeIntervalSince(hit.fetched) < maxAge { return hit.clips }
        guard let nhlID = await NHLStrengthService.shared.resolveID(espnGameID: espnGameID, awayAbbr: awayAbbr, homeAbbr: homeAbbr, start: start),
              let url = URL(string: "https://api-web.nhle.com/v1/gamecenter/\(nhlID)/landing"),
              let (data, _) = try? await HockeyNowHTTP.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return cache[espnGameID]?.clips ?? [] }
        let parsed = GoalClipParser.parse(root)
        cache[espnGameID] = (Date(), parsed)
        return parsed
    }
}

/// After a favourite team's goal, waits for the NHL to post the clip and then sends a "highlight ready" alert
/// whose tap target is the clip itself. Gated by the `goal_clip_alerts_enabled` setting.
@MainActor
final class GoalClipWatcher {
    static let shared = GoalClipWatcher()
    private var tasks: [String: Task<Void, Never>] = [:]

    func watch(game: ESPNEvent) {
        guard hockeyNowBool("goal_clip_alerts_enabled", default: false),
              UserDefaults.standard.bool(forKey: "notifications_enabled_toggle"),
              let away = game.awayTeam?.team.threeLetterAbbreviation, let home = game.homeTeam?.team.threeLetterAbbreviation,
              hockeyNowFavouriteTeams().contains(where: { $0 == away || $0 == home }) else { return }
        let id = game.id, start = game.systemCalendarDate
        tasks[id]?.cancel()
        tasks[id] = Task { [weak self] in
            let known = Set(await GoalClipService.shared.clips(espnGameID: id, awayAbbr: away, homeAbbr: home, start: start, maxAge: 0).map(\.id))
            for _ in 0..<24 {                                   // ~12 minutes at 30 s
                try? await Task.sleep(for: .seconds(30))
                if Task.isCancelled { return }
                let latest = await GoalClipService.shared.clips(espnGameID: id, awayAbbr: away, homeAbbr: home, start: start, maxAge: 0)
                if let fresh = latest.first(where: { !known.contains($0.id) }) {
                    NotificationManager.post(title: "Highlight: \(fresh.scorer) (\(fresh.team))",
                                             body: "\(fresh.periodLabel) \(fresh.time) · \(away) \(fresh.score) \(home)",
                                             identifier: "clip-\(id)-\(fresh.id)", url: fresh.url)
                    break
                }
            }
            self?.tasks[id] = nil
        }
    }
}

/// "HIGHLIGHTS" list for a game; each row opens the NHL clip in the browser.
struct GoalClipsSection: View {
    let game: ESPNEvent
    @State private var clips: [GoalClip] = []

    var body: some View {
        Group {
            if !clips.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("HIGHLIGHTS").font(.system(size: 10, weight: .black, design: .monospaced)).foregroundColor(.secondary)
                    ForEach(clips) { clip in
                        Link(destination: clip.url) {
                            HStack(spacing: 6) {
                                Image(systemName: "play.rectangle.fill").foregroundColor(.amber)
                                Text("\(clip.periodLabel) \(clip.time)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(.blue)
                                Text("\(clip.team) · \(clip.scorer)").font(.system(size: 10, design: .monospaced)).lineLimit(1)
                                Spacer(minLength: 0)
                                Text(clip.score).font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Watch highlight: \(clip.scorer), \(clip.team), \(clip.periodLabel) \(clip.time)")
                    }
                }
                .padding(.horizontal, 18)
            }
        }
        .task(id: "\(game.id)-\(game.abstractState)") {
            guard game.abstractState != "Preview", let away = game.awayTeam?.team.threeLetterAbbreviation,
                  let home = game.homeTeam?.team.threeLetterAbbreviation else { return }
            while !Task.isCancelled {
                clips = await GoalClipService.shared.clips(espnGameID: game.id, awayAbbr: away, homeAbbr: home,
                                                           start: game.systemCalendarDate, maxAge: game.abstractState == "Final" ? 3600 : 30)
                if game.abstractState == "Final" { break }
                try? await Task.sleep(for: .seconds(45))
            }
        }
    }
}
