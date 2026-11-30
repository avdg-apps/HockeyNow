import XCTest
@testable import hockeynow

@MainActor
final class GoalClipParserTests: XCTestCase {
    private func parse(_ json: String) -> [GoalClip] {
        let root = try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
        return GoalClipParser.parse(root)
    }

    func testParsesGoalsThatHaveAClipLink() {
        let clips = parse("""
        {"summary":{"scoring":[
          {"periodDescriptor":{"number":1,"periodType":"REG"},"goals":[
            {"name":{"default":"C. McDavid"},"teamAbbrev":{"default":"EDM"},"timeInPeriod":"05:12","awayScore":1,"homeScore":0,
             "highlightClipSharingUrl":"https://nhl.com/video/abc"},
            {"name":{"default":"No Clip"},"teamAbbrev":"CGY","timeInPeriod":"09:00","awayScore":1,"homeScore":1}]},
          {"periodDescriptor":{"number":4,"periodType":"OT"},"goals":[
            {"firstName":{"default":"Nazem"},"lastName":{"default":"Kadri"},"teamAbbrev":"CGY","timeInPeriod":"01:10","awayScore":1,"homeScore":2,
             "highlightClipSharingUrl":"https://nhl.com/video/def"}]}]}}
        """)
        XCTAssertEqual(clips.count, 2)
        XCTAssertEqual(clips[0].scorer, "C. McDavid")
        XCTAssertEqual(clips[0].team, "EDM")
        XCTAssertEqual(clips[0].periodLabel, "P1")
        XCTAssertEqual(clips[0].score, "1–0")
        XCTAssertEqual(clips[0].url.absoluteString, "https://nhl.com/video/abc")
        XCTAssertEqual(clips[1].scorer, "Nazem Kadri")
        XCTAssertEqual(clips[1].periodLabel, "OT")
        XCTAssertEqual(Set(clips.map(\.id)).count, 2)
    }

    func testIgnoresNonHttpsLinksAndMissingSections() {
        XCTAssertTrue(parse(#"{"summary":{"scoring":[{"periodDescriptor":{"number":1},"goals":[{"highlightClipSharingUrl":"http://x.com/a"}]}]}}"#).isEmpty)
        XCTAssertTrue(parse("{}").isEmpty)
        XCTAssertTrue(parse(#"{"summary":{}}"#).isEmpty)
    }
}
