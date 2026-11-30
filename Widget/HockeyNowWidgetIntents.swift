import AppIntents
import WidgetKit
import Foundation

// This file must be a member of BOTH the app target and the widget target.
// macOS looks up widget intents under the host app's bundle ID, so the app has to contain them too.

enum ScoreboardPaging { static let key = "scoreboardOffset" }

struct TeamChoiceIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Team" }
    static var description: IntentDescription { IntentDescription("Which team the widget follows.") }

    @Parameter(title: "Team", default: "TOR")
    var team: String

    init() {}
    init(team: String) { self.team = team }
}

// Widgets can't scroll, so the up/down arrows move the list by one page, which is the closest WidgetKit allows.
struct ScoreboardPageIntent: AppIntent {
    static var title: LocalizedStringResource { "Show other games" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Start") var start: Int

    init() {}
    init(start: Int) { self.start = start }

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(start, forKey: ScoreboardPaging.key)
        WidgetCenter.shared.reloadTimelines(ofKind: "HockeyNowScoreboardWidget")
        return .result()
    }
}
