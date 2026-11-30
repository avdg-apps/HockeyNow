import SwiftUI

/// Goal / assist / shot-on-goal weights. The box-score reader only knows these three stats, so presets are limited to them.
struct FantasyPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let goal: Double
    let assist: Double
    let shot: Double

    static let storageKey = "fantasy_scoring_preset"
    static let all: [FantasyPreset] = [
        FantasyPreset(id: "standard", name: "Standard", goal: 3, assist: 2, shot: 0.5),
        FantasyPreset(id: "points", name: "Points only", goal: 1, assist: 1, shot: 0),
        FantasyPreset(id: "shots", name: "Shot volume", goal: 3, assist: 2, shot: 1),
        FantasyPreset(id: "goals", name: "Goals first", goal: 5, assist: 2, shot: 0.25)
    ]

    static var current: FantasyPreset {
        let id = UserDefaults.standard.string(forKey: storageKey)
        return all.first { $0.id == id } ?? all[0]
    }

    static func number(_ value: Double) -> String { value == value.rounded() ? String(Int(value)) : String(value) }

    var summary: String {
        var parts = ["Goal \(Self.number(goal))", "Assist \(Self.number(assist))"]
        if shot > 0 { parts.append("Shot on goal \(Self.number(shot))") }
        return parts.joined(separator: " · ")
    }

    func points(goals: Int, assists: Int, shots: Int) -> Double {
        Double(goals) * goal + Double(assists) * assist + Double(shots) * shot
    }
}

enum FantasyTrend {
    enum Direction { case up, flat, down }

    /// Season average fantasy points per game from goals, assists and games played (shots aren't in the season feed).
    static func seasonAverage(goals: Int, assists: Int, games: Int, preset: FantasyPreset) -> Double? {
        games > 0 ? (Double(goals) * preset.goal + Double(assists) * preset.assist) / Double(games) : nil
    }

    /// Today's total compared with the player's season average. ±25 % counts as flat.
    static func direction(today: Double, average: Double?) -> Direction? {
        guard let average, average > 0 else { return nil }
        if today > average * 1.25 { return .up }
        if today < average * 0.75 { return .down }
        return .flat
    }

    static func symbol(_ direction: Direction) -> String {
        switch direction {
        case .up: return "arrow.up.right"
        case .flat: return "arrow.right"
        case .down: return "arrow.down.right"
        }
    }
}
