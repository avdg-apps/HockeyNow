import XCTest
@testable import hockeynow

@MainActor
final class ExtraAlertRulesTests: XCTestCase {
    func testDaytimeQuietWindow() {
        XCTAssertTrue(QuietHours.contains(minute: 600, start: 540, end: 1020))
        XCTAssertFalse(QuietHours.contains(minute: 1020, start: 540, end: 1020))   // end is exclusive
        XCTAssertTrue(QuietHours.contains(minute: 540, start: 540, end: 1020))
    }

    func testOvernightWindowCrossesMidnight() {
        let start = 22 * 60, end = 7 * 60
        XCTAssertTrue(QuietHours.contains(minute: 23 * 60 + 30, start: start, end: end))
        XCTAssertTrue(QuietHours.contains(minute: 3 * 60, start: start, end: end))
        XCTAssertFalse(QuietHours.contains(minute: 12 * 60, start: start, end: end))
        XCTAssertFalse(QuietHours.contains(minute: 7 * 60, start: start, end: end))
    }

    func testEmptyWindowIsNeverQuiet() {
        XCTAssertFalse(QuietHours.contains(minute: 0, start: 300, end: 300))
    }

    func testIsActiveHonoursTheSwitch() {
        let defaults = UserDefaults.standard
        defer { ["quiet_hours_enabled", "quiet_hours_start", "quiet_hours_end"].forEach(defaults.removeObject(forKey:)) }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!
        let midnight = calendar.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 0, minute: 30))!
        defaults.set(false, forKey: "quiet_hours_enabled")
        XCTAssertFalse(QuietHours.isActive(now: midnight, calendar: calendar))
        defaults.set(true, forKey: "quiet_hours_enabled")
        XCTAssertTrue(QuietHours.isActive(now: midnight, calendar: calendar))   // default 22:00–07:00
    }

    func testClockParsing() {
        XCTAssertEqual(ExtraAlertRules.secondsRemaining(from: "4:32") ?? 0, 272, accuracy: 1e-9)
        XCTAssertEqual(ExtraAlertRules.secondsRemaining(from: "45.3") ?? 0, 45.3, accuracy: 1e-9)
        XCTAssertNil(ExtraAlertRules.secondsRemaining(from: ""))
        XCTAssertNil(ExtraAlertRules.secondsRemaining(from: nil))
        XCTAssertNil(ExtraAlertRules.secondsRemaining(from: "abc"))
    }

    func testCloseLateRule() {
        XCTAssertTrue(ExtraAlertRules.isCloseLate(period: 3, margin: 1, secondsRemaining: 299))
        XCTAssertTrue(ExtraAlertRules.isCloseLate(period: 3, margin: 0, secondsRemaining: 300))
        XCTAssertFalse(ExtraAlertRules.isCloseLate(period: 3, margin: 1, secondsRemaining: 301))
        XCTAssertFalse(ExtraAlertRules.isCloseLate(period: 3, margin: 2, secondsRemaining: 100))
        XCTAssertFalse(ExtraAlertRules.isCloseLate(period: 2, margin: 0, secondsRemaining: 100))
        XCTAssertFalse(ExtraAlertRules.isCloseLate(period: 4, margin: 0, secondsRemaining: 100))
        XCTAssertFalse(ExtraAlertRules.isCloseLate(period: 3, margin: 0, secondsRemaining: nil))
    }
}
