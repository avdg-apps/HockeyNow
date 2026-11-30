import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Builds an RFC 5545 calendar file from games the app already has.
enum ICSCalendar {
    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    /// Folds a content line at 75 octets, continuing with CRLF + space, without splitting a character.
    static func fold(_ line: String) -> String {
        var output = "", octets = 0
        for character in line {
            let size = String(character).utf8.count
            if octets + size > 75 { output += "\r\n "; octets = 1 }
            output.append(character)
            octets += size
        }
        return output
    }

    static func utcStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    static func make(games: [ESPNEvent], calendarName: String, reminderMinutes: Int?,
                     gameLength: TimeInterval = 3 * 3600, now: Date = Date()) -> String {
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//HockeyNow//Schedule//EN", "CALSCALE:GREGORIAN",
                     "METHOD:PUBLISH", "X-WR-CALNAME:\(escape(calendarName))"]
        let stamp = utcStamp(now)
        for game in games {
            guard let start = game.systemCalendarDate, let away = game.awayTeam, let home = game.homeTeam else { continue }
            let awayAbbr = away.team.threeLetterAbbreviation, homeAbbr = home.team.threeLetterAbbreviation
            let summary = "\(awayAbbr) @ \(homeAbbr)" + (game.isPlayoffGame ? " (Playoffs)" : (game.isPreseasonGame ? " (Preseason)" : ""))
            lines += ["BEGIN:VEVENT", "UID:game-\(game.id)@hockeynow", "DTSTAMP:\(stamp)",
                      "DTSTART:\(utcStamp(start))", "DTEND:\(utcStamp(start.addingTimeInterval(gameLength)))",
                      "SUMMARY:\(escape(summary))",
                      "DESCRIPTION:\(escape("\(away.team.safeDisplayName) at \(home.team.safeDisplayName)"))"]
            if let venue = game.venueDisplayText { lines.append("LOCATION:\(escape(venue))") }
            if let reminderMinutes, reminderMinutes > 0 {
                lines += ["BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:\(escape(summary))", "TRIGGER:-PT\(reminderMinutes)M", "END:VALARM"]
            }
            lines.append("END:VEVENT")
        }
        lines.append("END:VCALENDAR")
        return lines.map { fold($0) }.joined(separator: "\r\n") + "\r\n"
    }
}

@MainActor
enum ScheduleExporter {
    static func upcomingGames(for teams: [String], from games: [ESPNEvent], now: Date = Date()) -> [ESPNEvent] {
        var seen = Set<String>()
        return games.filter { game in
            guard game.abstractState == "Preview", let start = game.systemCalendarDate, start > now,
                  let away = game.awayTeam?.team.threeLetterAbbreviation, let home = game.homeTeam?.team.threeLetterAbbreviation,
                  teams.contains(away) || teams.contains(home) else { return false }
            return seen.insert(game.id).inserted
        }
        .sorted { ($0.systemCalendarDate ?? .distantFuture) < ($1.systemCalendarDate ?? .distantFuture) }
    }

    /// Returns a short status line for the UI.
    static func export(fetcher: ESPNNHLFetcher, reminderMinutes: Int?) -> String {
        let teams = hockeyNowFavouriteTeams()
        guard !teams.isEmpty else { return "Choose a favourite team first." }
        let games = upcomingGames(for: teams, from: fetcher.rawFetchedGames + fetcher.seasonGames)
        guard !games.isEmpty else { return "No upcoming games are loaded yet." }
        let name = teams.count == 1 ? "\(teams[0]) schedule" : "HockeyNow schedule"
        let text = ICSCalendar.make(games: games, calendarName: name, reminderMinutes: reminderMinutes)
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(name).ics"
        panel.allowedContentTypes = [UTType(filenameExtension: "ics") ?? .data]
        panel.level = .floating
        guard panel.runModal() == .OK, let url = panel.url else { return "Export cancelled." }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.open(url)
            return "Saved \(games.count) games."
        } catch {
            return "Couldn't save the file."
        }
    }
}

struct ScheduleExportRow: View {
    @ObservedObject var fetcher: ESPNNHLFetcher
    @AppStorage("ics_reminder_minutes") private var reminder = 30
    @State private var status = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            SettingsRow(label: "Export schedule to Calendar") {
                Picker("", selection: $reminder) {
                    Text("No reminder").tag(0)
                    Text("15 min before").tag(15)
                    Text("30 min before").tag(30)
                    Text("1 hour before").tag(60)
                }.pickerStyle(.menu).labelsHidden().frame(width: 130)
            }
            HStack(spacing: 8) {
                Button("Export .ics…") { status = ScheduleExporter.export(fetcher: fetcher, reminderMinutes: reminder == 0 ? nil : reminder) }
                    .controlSize(.small)
                Text(status).font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
            }
            Text("Upcoming games for your favourite teams. Calendar opens the file so you can import it.")
                .font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
        }
    }
}
