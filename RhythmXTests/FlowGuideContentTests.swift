import XCTest
@testable import RhythmX

final class FlowGuideContentTests: XCTestCase {

    private var allText: [String] {
        FlowGuideContent.entries.flatMap { [$0.title, $0.usual, $0.reasons, $0.urgentNote ?? ""] + $0.clinician + $0.urgent }
            + FlowGuideContent.help.flatMap { [$0.title] + $0.signs }
            + [FlowGuideContent.cannotTell, FlowGuideContent.applies, FlowGuideContent.rangesHeldBack, FlowGuideContent.howCounted]
            + Event.EventType.allCases.map(EnergyHistory.hormoneLine(for:))
    }

    func testEveryTopicHasOneCompleteEntry() {
        XCTAssertEqual(FlowGuideContent.entries.map(\.topic), FlowInsights.Topic.allCases)
        for entry in FlowGuideContent.entries {
            XCTAssertFalse(entry.usual.isEmpty)
            XCTAssertFalse(entry.reasons.isEmpty)
            XCTAssertGreaterThanOrEqual(entry.clinician.count, 3, entry.title)
            XCTAssertGreaterThanOrEqual(entry.sources.count, 3, entry.title)
            XCTAssertTrue(entry.urgent.isEmpty == (entry.urgentNote != nil), entry.title)
        }
    }

    func testSourcesAreSecureLinks() {
        for source in FlowGuideContent.entries.flatMap(\.sources) + FlowGuideContent.helpSources {
            XCTAssertEqual(source.url.scheme, "https", source.title)
        }
    }

    func testSoakingAndHeavyBleedingWithDizzinessAreUrgent() throws {
        let urgent = try XCTUnwrap(FlowGuideContent.help.first { $0.title.hasPrefix("Get urgent care") })
        XCTAssertTrue(urgent.signs.contains { $0.contains("every hour for several hours") })
        XCTAssertTrue(urgent.signs.contains { $0.contains("Heavy bleeding with dizziness") })
        XCTAssertTrue(FlowGuideContent.help[0].title.contains("emergency"))
        XCTAssertEqual(FlowGuideContent.helpMain.count, 3)
        XCTAssertTrue(FlowGuideContent.helpMain.allSatisfy(urgent.signs.contains), "the signs always on screen are same-day ones")
    }

    func testTheTextUsesTheNewNameAndKeepsOutWhatTheResearchRulesOut() {
        for text in allText {
            if text.contains("PCOS") { XCTAssertTrue(text.contains("PMOS (formerly PCOS)"), text) }
            for banned in ["you have ", "your risk", "moon", "lunar", "personality", "detox", "color", "colour", "toxins",
                           "cycle syncing", "28 days", "\u{2014}", "\u{2013}"] {
                XCTAssertFalse(text.localizedCaseInsensitiveContains(banned), "\(banned): \(text)")
            }
        }
    }

    func testTheTextMatchesTheLimitsTheAppUses() {
        let long = FlowGuideContent.entry(for: .long).usual
        XCTAssertTrue(long.contains("\(FlowInsights.shortestUsual) to \(FlowInsights.longestUsual) days"))
        XCTAssertTrue(FlowGuideContent.entry(for: .short).usual.contains("under \(FlowInsights.shortestUsual) days"))
        XCTAssertTrue(FlowGuideContent.entry(for: .irregular).usual.contains("\(FlowInsights.widestUsualRange) days"))
    }
}
