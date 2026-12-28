import SwiftUI
import Combine

struct RosterMove: Codable, Identifiable {
    let id, team, date, text: String

    var category: String {
        let t = text.lowercased()
        if t.contains("injured reserve") || t.contains("ltir") {
            return t.contains("activated") ? "Activated" : "IR / LTIR"
        }
        if t.contains("waivers") { return "Waivers" }
        if t.contains("recalled") { return "Recalled" }
        if t.contains("assigned") || t.contains("loaned") { return "Assigned" }
        if t.contains("activated") { return "Activated" }
        if t.contains("traded") || t.contains("acquired") { return "Traded" }
        if t.contains("signed") { return "Signed" }
        return "Other"
    }
}

@MainActor
final class TransactionStore: ObservableObject {
    static let shared = TransactionStore()
    private let key = "transaction_history"
    @Published private(set) var moves: [RosterMove] = []
    @Published private(set) var failed = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([RosterMove].self, from: data) {
            moves = saved
        }
    }

    func record(_ items: [[String: Any]]) {
        var byID = Dictionary(moves.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for item in items {
            let text = (item["description"] as? String) ?? (item["text"] as? String) ?? ""
            guard !text.isEmpty else { continue }
            let team = item["team"] as? [String: Any]
            let name = (team?["displayName"] as? String) ?? ""
            let abbr = (team?["abbreviation"] as? String).map { NHLStrengthService.canonical($0) }
                ?? nhlAllTeams.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.abbreviation
                ?? ""
            let date = (item["date"] as? String) ?? ""
            let id = "\(abbr)|\(date)|\(text)"
            byID[id] = RosterMove(id: id, team: abbr, date: date, text: text)
        }
        moves = Array(byID.values.sorted { $0.date > $1.date }.prefix(100))
        UserDefaults.standard.set(try? JSONEncoder().encode(moves), forKey: key)
    }

    func refresh() async {
        guard let url = URL(string: "https://site.api.espn.com/apis/site/v2/sports/hockey/nhl/transactions"),
              let (data, _) = try? await HockeyNowHTTP.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["transactions"] as? [[String: Any]] else {
            failed = true
            return
        }
        failed = false
        record(items)
    }
}

struct TransactionsView: View {
    @ObservedObject private var store = TransactionStore.shared
    @StateObject private var rumors = TradeRumorsService()
    @State private var showRumors = false
    @State private var filter = "All"
    private let filters = ["All", "Recalled", "Assigned", "Waivers", "IR / LTIR", "Activated", "Traded", "Signed", "Other"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("TRANSACTIONS").font(.system(size: 11, weight: .black, design: .monospaced)).foregroundColor(.secondary)

                HStack(spacing: 6) {
                    pill("Confirmed", selected: !showRumors) { showRumors = false }
                    pill("Rumors & news", selected: showRumors) { showRumors = true }
                }

                if showRumors {
                    note("Unconfirmed: headlines from hockey news feeds.")
                    card {
                        ForEach(rumors.items) { item in
                            VStack(alignment: .leading, spacing: 1) {
                                if let url = URL(string: item.link) {
                                    Link(destination: url) { headline(item.title) }.buttonStyle(.plain)
                                } else {
                                    headline(item.title)
                                }
                                note("\(item.source) \(item.teams.joined(separator: " "))")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                        }
                    }
                    .task { await rumors.load() }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(filters, id: \.self) { name in
                                pill(name, selected: filter == name) { filter = name }
                            }
                        }
                    }
                    if store.failed { note("Couldn't reach ESPN. Showing saved moves.") }
                    let moves = store.moves.filter { filter == "All" || $0.category == filter }
                    if moves.isEmpty { note("No moves to show.") }
                    card { ForEach(moves) { MoveRow(move: $0) } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
        .task { await store.refresh() }
    }

    private func pill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .foregroundColor(selected ? .black : .primary)
                .background(Capsule().fill(selected ? Color.amber : Color.primary.opacity(0.07)))
        }
        .buttonStyle(.plain)
    }

    private func headline(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .semibold, design: .monospaced)).multilineTextAlignment(.leading)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        LazyVStack(alignment: .leading, spacing: 0, content: content)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct MoveRow: View {
    let move: RosterMove
    var showTeam = true
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(move.text).font(.system(size: 11, weight: .semibold, design: .monospaced))
                Text((showTeam ? "\(move.team) · " : "") + String(move.date.prefix(10)))
                    .font(.system(size: 9, design: .monospaced)).foregroundColor(.secondary)
            }
            Spacer()
            Text(move.category.uppercased())
                .font(.system(size: 8, weight: .black, design: .monospaced))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(color.opacity(0.2)))
                .foregroundColor(color)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
    }

    private var color: Color {
        switch move.category {
        case "IR / LTIR": return .red
        case "Waivers": return .orange
        case "Activated", "Recalled", "Signed": return .green
        default: return .blue
        }
    }
}

struct TeamMovesSection: View {
    let team: String
    @ObservedObject private var store = TransactionStore.shared
    var body: some View {
        let moves = Array(store.moves.filter { $0.team == team }.prefix(5))
        VStack(alignment: .leading, spacing: 4) {
            Text("RECENT MOVES").font(.system(size: 10, weight: .black, design: .monospaced)).foregroundColor(.secondary)
            VStack(alignment: .leading, spacing: 0) {
                if moves.isEmpty {
                    Text("No recent moves.").font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary).padding(10)
                }
                ForEach(moves) { MoveRow(move: $0, showTeam: false) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .task { await store.refresh() }
    }
}

struct InjuryPill: View {
    let teamName: String
    @ObservedObject private var report = InjuryReport.shared
    var body: some View {
        let all = report.entries(forTeamName: teamName)
        let out = all.filter(\.isOut).count
        VStack {
            if !all.isEmpty {
                Text("\(out) OUT · \(all.count - out) OTHER").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundStyle(.red)
            }
        }
        .frame(minHeight: 10)
        .task { await report.load() }
    }
}
