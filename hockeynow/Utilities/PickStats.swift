import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct TeamPickAccuracy: Identifiable, Equatable {
    let team: String
    var picks = 0
    var correct = 0
    var id: String { team }
    var percentage: Int { picks == 0 ? 0 : Int((Double(correct) / Double(picks) * 100).rounded()) }
}

struct PickStats: Equatable {
    var total = 0
    var correct = 0
    /// Positive = current run of correct picks, negative = current run of misses.
    var currentStreak = 0
    var bestWinStreak = 0
    var worstLossStreak = 0
    var byTeam: [TeamPickAccuracy] = []

    var percentage: Int { total == 0 ? 0 : Int((Double(correct) / Double(total) * 100).rounded()) }
    var recordText: String { "\(correct)-\(total - correct)" }
    var streakText: String { currentStreak == 0 ? "—" : (currentStreak > 0 ? "W\(currentStreak)" : "L\(-currentStreak)") }

    var shareText: String {
        var lines = ["HockeyNow Pick'em: \(recordText) (\(percentage)%) · streak \(streakText) · best W\(bestWinStreak)"]
        let best = byTeam.filter { $0.picks >= 3 }.sorted { ($0.percentage, $0.picks) > ($1.percentage, $1.picks) }.prefix(3)
        if !best.isEmpty { lines.append("Best calls: " + best.map { "\($0.team) \($0.correct)/\($0.picks)" }.joined(separator: ", ")) }
        return lines.joined(separator: "\n")
    }
}

enum PickStatsBuilder {
    /// `graded` must be oldest-first (as `PicksFantasyStore.gradedPicks` returns it).
    static func make(from graded: [(pick: GamePick, correct: Bool)]) -> PickStats {
        var stats = PickStats()
        var teams: [String: TeamPickAccuracy] = [:]
        for entry in graded {
            stats.total += 1
            var team = teams[entry.pick.pick] ?? TeamPickAccuracy(team: entry.pick.pick)
            team.picks += 1
            if entry.correct {
                stats.correct += 1; team.correct += 1
                stats.currentStreak = max(stats.currentStreak, 0) + 1
            } else {
                stats.currentStreak = min(stats.currentStreak, 0) - 1
            }
            stats.bestWinStreak = max(stats.bestWinStreak, stats.currentStreak)
            stats.worstLossStreak = max(stats.worstLossStreak, -stats.currentStreak)
            teams[entry.pick.pick] = team
        }
        stats.byTeam = teams.values.sorted {
            if $0.picks != $1.picks { return $0.picks > $1.picks }
            if $0.percentage != $1.percentage { return $0.percentage > $1.percentage }
            return $0.team < $1.team
        }
        return stats
    }
}

extension PicksFantasyStore {
    func stats(finals: [ESPNEvent]) -> PickStats { PickStatsBuilder.make(from: gradedPicks(finals: finals)) }
}

struct PickShareCard: View {
    let stats: PickStats

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PICK'EM").font(.system(size: 11, weight: .black, design: .monospaced)).foregroundColor(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(stats.recordText).font(.system(size: 34, weight: .black, design: .monospaced))
                Text("\(stats.percentage)%").font(.system(size: 18, weight: .bold, design: .monospaced)).foregroundColor(.orange)
            }
            Text("Streak \(stats.streakText) · Best W\(stats.bestWinStreak)").font(.system(size: 12, weight: .semibold, design: .monospaced))
            ForEach(stats.byTeam.prefix(4)) { team in
                HStack {
                    Text(team.team).font(.system(size: 11, weight: .bold, design: .monospaced))
                    Spacer()
                    Text("\(team.correct)/\(team.picks)").font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
                }
            }
            Text("HockeyNow").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(.secondary)
        }
        .padding(16)
        .frame(width: 260, alignment: .leading)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

@MainActor
enum PickShareExporter {
    static func image(for stats: PickStats) -> NSImage? {
        let renderer = ImageRenderer(content: PickShareCard(stats: stats))
        renderer.scale = 2
        return renderer.nsImage
    }

    static func copyImage(for stats: PickStats) {
        guard let image = image(for: stats) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }

    static func copyText(for stats: PickStats) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(stats.shareText, forType: .string)
    }

    static func savePNG(for stats: PickStats) {
        guard let image = image(for: stats), let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "HockeyNow-Pickem.png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? png.write(to: url, options: .atomic)
    }
}
