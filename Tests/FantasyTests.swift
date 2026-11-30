import XCTest
@testable import hockeynow

@MainActor
final class FantasyTests: XCTestCase {
    override func setUp() { UserDefaults.standard.removeObject(forKey: FantasyPreset.storageKey) }
    override func tearDown() { UserDefaults.standard.removeObject(forKey: FantasyPreset.storageKey) }

    func testStandardPresetIsTheDefault() {
        XCTAssertEqual(FantasyPreset.current.id, "standard")
        XCTAssertEqual(FantasyPreset.current.points(goals: 1, assists: 2, shots: 4), 9, accuracy: 1e-9)
        XCTAssertEqual(FantasyScoring.summary, "Goal 3 · Assist 2 · Shot on goal 0.5")
    }

    func testSelectedPresetChangesLinePoints() {
        UserDefaults.standard.set("points", forKey: FantasyPreset.storageKey)
        XCTAssertEqual(FantasyScoring.Line(goals: 2, assists: 1, shots: 10).points, 3, accuracy: 1e-9)
        XCTAssertEqual(FantasyScoring.summary, "Goal 1 · Assist 1")
    }

    func testUnknownPresetFallsBackToStandard() {
        UserDefaults.standard.set("nonsense", forKey: FantasyPreset.storageKey)
        XCTAssertEqual(FantasyPreset.current.id, "standard")
    }

    func testPresetIDsAreUnique() {
        XCTAssertEqual(Set(FantasyPreset.all.map(\.id)).count, FantasyPreset.all.count)
    }

    func testSeasonAverage() {
        XCTAssertEqual(FantasyTrend.seasonAverage(goals: 10, assists: 20, games: 20, preset: FantasyPreset.all[0]) ?? 0, 3.5, accuracy: 1e-9)
        XCTAssertNil(FantasyTrend.seasonAverage(goals: 1, assists: 1, games: 0, preset: FantasyPreset.all[0]))
    }

    func testTrendDirectionUsesAQuarterBand() {
        XCTAssertEqual(FantasyTrend.direction(today: 3.0, average: 2.0), .up)
        XCTAssertEqual(FantasyTrend.direction(today: 1.0, average: 2.0), .down)
        XCTAssertEqual(FantasyTrend.direction(today: 2.0, average: 2.0), .flat)
        XCTAssertNil(FantasyTrend.direction(today: 2.0, average: nil))
        XCTAssertNil(FantasyTrend.direction(today: 2.0, average: 0))
    }
}
