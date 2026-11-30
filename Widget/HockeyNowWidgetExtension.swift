import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Shared NHL API access (widgets run in their own process, so they fetch their own data)

enum NHLWeb {
    static let networkHint = "Can't reach the NHL. In the widget target, turn on App Sandbox > Outgoing Connections (Client)."

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// nil means the request or the parsing failed (as opposed to "succeeded with no games").
    static func json(_ path: String) async -> [String: Any]? {
        guard let url = URL(string: "https://api-web.nhle.com/v1/\(path)") else { return nil }
        for attempt in 0..<2 {
            if let (data, response) = try? await session.data(from: url),
               (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true,
               let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return object }
            if attempt == 0 { try? await Task.sleep(for: .seconds(1)) }
        }
        return nil
    }

    /// Today's date in the NHL's schedule time zone, e.g. "2026-11-25".
    static func easternDate(offsetDays: Int = 0) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        let day = calendar.date(byAdding: .day, value: offsetDays, to: .now) ?? .now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: day)
    }

    static func text(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        return (value as? [String: Any])?["default"] as? String
    }
}

// MARK: - Team widget (small, medium, large)

struct UpcomingGame: Identifiable {
    let id: Int
    let opponent: String
    let isHome: Bool
    let start: Date
}

struct WidgetData {
    var team: String
    var upcoming: [UpcomingGame] = []
    var record = ""
    var points = 0
    var divisionRank = 0
    var divisionName = ""
    var error: String? = nil
    var next: UpcomingGame? { upcoming.first }
}

struct TeamEntry: TimelineEntry { let date: Date; let data: WidgetData }

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TeamEntry {
        let soon = Date.now.addingTimeInterval(7200)
        let games = (0..<4).map { UpcomingGame(id: $0, opponent: ["MTL", "BOS", "OTT", "DET"][$0], isHome: $0 % 2 == 0, start: soon.addingTimeInterval(Double($0) * 172_800)) }
        return TeamEntry(date: .now, data: WidgetData(team: "TOR", upcoming: games, record: "5-2-1", points: 11, divisionRank: 2, divisionName: "Atlantic"))
    }

    func snapshot(for configuration: TeamChoiceIntent, in context: Context) async -> TeamEntry { await load(configuration.team) }

    func timeline(for configuration: TeamChoiceIntent, in context: Context) async -> Timeline<TeamEntry> {
        let entry = await load(configuration.team)
        let refresh: TimeInterval = (entry.data.next?.start.timeIntervalSinceNow ?? 3600) < 3600 ? 5 * 60 : 20 * 60
        return Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(refresh)))
    }

    private func load(_ teamText: String) async -> TeamEntry {
        let team = teamText.trimmingCharacters(in: .whitespaces).uppercased()
        var data = WidgetData(team: team)
        let plain = ISO8601DateFormatter()
        let schedule = await NHLWeb.json("club-schedule-season/\(team)/now")
        if schedule == nil { data.error = NHLWeb.networkHint }
        else if (schedule?["games"] as? [[String: Any]]) == nil { data.error = "No schedule found for \"\(team)\". Use a 3-letter code like EDM." }
        if let schedule, let games = schedule["games"] as? [[String: Any]] {
            for game in games {
                guard let text = game["startTimeUTC"] as? String, let start = plain.date(from: text), start > .now.addingTimeInterval(-3 * 3600) else { continue }
                let state = (game["gameState"] as? String) ?? "FUT"
                if state == "FINAL" || state == "OFF" { continue }
                let away = NHLWeb.text((game["awayTeam"] as? [String: Any])?["abbrev"]) ?? ""
                let home = NHLWeb.text((game["homeTeam"] as? [String: Any])?["abbrev"]) ?? ""
                let isHome = home == team
                data.upcoming.append(UpcomingGame(id: game["id"] as? Int ?? data.upcoming.count, opponent: isHome ? away : home, isHome: isHome, start: start))
                if data.upcoming.count == 4 { break }
            }
        }
        if let standings = await NHLWeb.json("standings/now"), let rows = standings["standings"] as? [[String: Any]] {
            let division = rows.first { NHLWeb.text($0["teamAbbrev"]) == team }?["divisionName"] as? String
            var rank = 0
            for row in rows where (row["divisionName"] as? String) == division {
                rank += 1
                if NHLWeb.text(row["teamAbbrev"]) == team {
                    let w = row["wins"] as? Int ?? 0, l = row["losses"] as? Int ?? 0, o = row["otLosses"] as? Int ?? 0
                    data.record = "\(w)-\(l)-\(o)"; data.points = row["points"] as? Int ?? 0
                    data.divisionRank = rank; data.divisionName = division ?? ""
                }
            }
        }
        return TeamEntry(date: .now, data: data)
    }
}

struct HockeyNowWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TeamEntry

    var body: some View {
        let d = entry.data
        VStack(alignment: .leading, spacing: 4) {
            Text(d.team).font(.system(size: 13, weight: .black, design: .monospaced)).foregroundStyle(.secondary)
            if let next = d.next {
                Text("\(next.isHome ? "vs" : "@") \(next.opponent)").font(.system(size: family == .systemSmall ? 22 : 26, weight: .black, design: .monospaced))
                Text(next.start, style: .relative).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(.orange)
                Text(next.start.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            } else if let error = d.error {
                Text(error).font(.system(size: 10, design: .monospaced)).foregroundStyle(.red)
            } else {
                Text("No game scheduled").font(.system(size: 12, design: .monospaced))
            }
            if family != .systemSmall, !d.record.isEmpty {
                Divider()
                Text("\(d.record) · \(d.points) pts").font(.system(size: 14, weight: .bold, design: .monospaced))
                Text("#\(d.divisionRank) in \(d.divisionName)").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
            if family == .systemLarge, d.upcoming.count > 1 {
                Divider()
                Text("COMING UP").font(.system(size: 9, weight: .black, design: .monospaced)).foregroundStyle(.secondary)
                ForEach(d.upcoming.dropFirst()) { game in
                    HStack {
                        Text("\(game.isHome ? "vs" : "@") \(game.opponent)").font(.system(size: 13, weight: .bold, design: .monospaced))
                        Spacer()
                        Text(game.start.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                    }
                }
            }
            if family == .systemLarge { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "hockeynow://team"))
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct HockeyNowWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "HockeyNowTeamWidget", intent: TeamChoiceIntent.self, provider: Provider()) { entry in
            HockeyNowWidgetView(entry: entry)
        }
        .configurationDisplayName("My team")
        .description("Next game and standings for your team.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Scoreboard widget (every game today)

struct ScoreGame: Identifiable {
    enum Phase { case upcoming, live, final }
    let id: Int
    let away: String
    let home: String
    let awayScore: Int
    let homeScore: Int
    let phase: Phase
    let start: Date?
    let detail: String   // "8:42 P2", "INT", "F", "F/OT"
}

struct ScoreboardEntry: TimelineEntry { let date: Date; let games: [ScoreGame]; var error: String? = nil; var offset = 0 }

struct ScoreboardProvider: TimelineProvider {
    func placeholder(in context: Context) -> ScoreboardEntry {
        ScoreboardEntry(date: .now, games: [
            ScoreGame(id: 1, away: "EDM", home: "CGY", awayScore: 2, homeScore: 1, phase: .live, start: nil, detail: "8:42 P2"),
            ScoreGame(id: 2, away: "TOR", home: "MTL", awayScore: 0, homeScore: 0, phase: .upcoming, start: .now.addingTimeInterval(3600), detail: ""),
            ScoreGame(id: 3, away: "BOS", home: "NYR", awayScore: 4, homeScore: 3, phase: .final, start: nil, detail: "F/OT")])
    }

    func getSnapshot(in context: Context, completion: @escaping (ScoreboardEntry) -> Void) {
        Task { completion(await load()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScoreboardEntry>) -> Void) {
        Task {
            let entry = await load()
            let anyLive = entry.games.contains { $0.phase == .live }
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(anyLive ? 2 * 60 : 15 * 60))))
        }
    }

    private func load() async -> ScoreboardEntry {
        var root = await NHLWeb.json("score/now")
        if root == nil { root = await NHLWeb.json("score/\(NHLWeb.easternDate())") }
        guard let root else { return ScoreboardEntry(date: .now, games: [], error: NHLWeb.networkHint) }
        var games = root["games"] as? [[String: Any]] ?? []
        if games.isEmpty, let dated = await NHLWeb.json("score/\(NHLWeb.easternDate())"), let datedGames = dated["games"] as? [[String: Any]] { games = datedGames }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        let parsed = games.compactMap { game -> ScoreGame? in
            guard let id = game["id"] as? Int, let away = game["awayTeam"] as? [String: Any], let home = game["homeTeam"] as? [String: Any],
                  let awayAbbr = NHLWeb.text(away["abbrev"]), let homeAbbr = NHLWeb.text(home["abbrev"]) else { return nil }
            let state = (game["gameState"] as? String) ?? "FUT"
            let period = game["periodDescriptor"] as? [String: Any]
            let number = period?["number"] as? Int ?? 0
            let type = period?["periodType"] as? String ?? "REG"
            let clock = game["clock"] as? [String: Any]
            let phase: ScoreGame.Phase = ["LIVE", "CRIT"].contains(state) ? .live : (["FINAL", "OFF"].contains(state) ? .final : .upcoming)
            var detail = ""
            switch phase {
            case .live:
                let label = type == "OT" ? "OT" : (type == "SO" ? "SO" : "P\(number)")
                detail = (clock?["inIntermission"] as? Bool) == true ? "INT \(label)" : "\(clock?["timeRemaining"] as? String ?? "") \(label)".trimmingCharacters(in: .whitespaces)
            case .final:
                detail = type == "REG" ? "F" : "F/\(type)"
            case .upcoming: break
            }
            return ScoreGame(id: id, away: awayAbbr, home: homeAbbr, awayScore: away["score"] as? Int ?? 0, homeScore: home["score"] as? Int ?? 0,
                             phase: phase, start: (game["startTimeUTC"] as? String).flatMap { plain.date(from: $0) }, detail: detail)
        }
        // Live games first, then upcoming by start time, then finals.
        let order: [ScoreGame.Phase: Int] = [.live: 0, .upcoming: 1, .final: 2]
        let sorted = parsed.sorted {
            if order[$0.phase]! != order[$1.phase]! { return order[$0.phase]! < order[$1.phase]! }
            return ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture)
        }
        return ScoreboardEntry(date: .now, games: sorted, offset: UserDefaults.standard.integer(forKey: ScoreboardPaging.key))
    }
}

struct ScoreboardWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ScoreboardEntry

    private var limit: Int { family == .systemLarge ? 6 : 3 }

    private func link(for game: ScoreGame) -> URL {
        URL(string: "hockeynow://game?away=\(game.away)&home=\(game.home)") ?? URL(string: "hockeynow://today")!
    }

    var body: some View {
        let maxStart = max(0, entry.games.count - limit)
        let start = min(max(entry.offset, 0), maxStart)
        let shown = Array(entry.games.dropFirst(start).prefix(limit))
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("TODAY").font(.system(size: 10, weight: .black, design: .monospaced)).foregroundStyle(.secondary)
                if entry.games.count > limit {
                    Text("\(start + 1)–\(start + shown.count) of \(entry.games.count)")
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                }
                Spacer()
                if entry.games.count > limit {
                    Button(intent: ScoreboardPageIntent(start: max(0, start - limit))) {
                        Image(systemName: "chevron.up").frame(width: 26, height: 18).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(start == 0)
                    Button(intent: ScoreboardPageIntent(start: min(maxStart, start + limit))) {
                        Image(systemName: "chevron.down").frame(width: 26, height: 18).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(start >= maxStart)
                }
            }
            if let error = entry.error {
                Text(error).font(.system(size: 10, design: .monospaced)).foregroundStyle(.red)
            } else if entry.games.isEmpty {
                Text("No games today").font(.system(size: 12, design: .monospaced))
            }
            ForEach(shown) { game in
                Link(destination: link(for: game)) { card(game) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "hockeynow://today"))
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func card(_ game: ScoreGame) -> some View {
        HStack(spacing: 8) {
            Text(game.away).frame(width: 38, alignment: .leading)
            Group {
                if game.phase == .upcoming { Text("@").foregroundStyle(.secondary) }
                else { Text("\(game.awayScore)–\(game.homeScore)") }
            }
            .frame(minWidth: 40)
            Text(game.home).frame(width: 38, alignment: .leading)
            Spacer(minLength: 0)
            status(game)
        }
        .font(.system(size: 13, weight: .bold, design: .monospaced))
        .padding(.horizontal, 10)
        .padding(.vertical, family == .systemLarge ? 10 : 7)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(Color.orange.opacity(0.7), lineWidth: game.phase == .live ? 1 : 0))
    }

    @ViewBuilder
    private func status(_ game: ScoreGame) -> some View {
        switch game.phase {
        case .upcoming:
            if let start = game.start { Text(start, format: .dateTime.hour().minute()).foregroundStyle(.secondary) }
        case .live:
            Text(game.detail).foregroundStyle(.orange)
        case .final:
            Text(game.detail).foregroundStyle(.secondary)
        }
    }
}

struct HockeyNowScoreboardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HockeyNowScoreboardWidget", provider: ScoreboardProvider()) { entry in
            ScoreboardWidgetView(entry: entry)
        }
        .configurationDisplayName("Scoreboard")
        .description("Every NHL game today: live scores, start times and finals.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct HockeyNowWidgetBundle: WidgetBundle {
    var body: some Widget {
        HockeyNowWidget()
        HockeyNowScoreboardWidget()
    }
}
