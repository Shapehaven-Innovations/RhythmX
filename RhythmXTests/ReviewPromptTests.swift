import XCTest
@testable import RhythmX

final class ReviewPromptTests: XCTestCase {

    private let calendar = Calendar.current
    private let now = Date(timeIntervalSince1970: 1_798_000_000)
    private var defaults: UserDefaults!
    private let suite = "ReviewPromptTests"

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now)! }

    private func event(_ offset: Int, tags: String = "Mood:Calm") -> Event {
        Event(eventType: .luteal, date: day(offset), note: "", tags: tags)
    }

    private func shouldAsk(days: Int = ReviewPrompt.minimumLoggedDays, version: String = "2.4",
                           last: ReviewPrompt.Record? = nil) -> Bool {
        ReviewPrompt.shouldAsk(loggedDays: days, version: version, last: last, now: now)
    }

    func testAsksAfterFiveLoggedDays() {
        XCTAssertFalse(shouldAsk(days: 4))
        XCTAssertTrue(shouldAsk(days: 5))
    }

    func testNeverAsksTwiceInOneVersion() {
        XCTAssertFalse(shouldAsk(version: "2.4", last: .init(version: "2.4", date: day(-400))))
        XCTAssertTrue(shouldAsk(version: "2.5", last: .init(version: "2.4", date: day(-400))))
    }

    func testWaits120DaysBetweenAsks() {
        XCTAssertFalse(shouldAsk(version: "2.5", last: .init(version: "2.4", date: day(-119))))
        XCTAssertTrue(shouldAsk(version: "2.5", last: .init(version: "2.4", date: day(-120))))
    }

    func testLoggedDaysCountsEachTaggedDayOnceAcrossLiveAndArchivedEvents() {
        let live = [event(0), event(0, tags: "Symptom:Cramps"), event(-1), event(-2, tags: "")]
        let block = ArchivedDataBlock(date: now, groupedEvents: [.init(eventType: .luteal, events: [event(-1), event(-30)])])
        XCTAssertEqual(ReviewPrompt.loggedDays(events: live, blocks: [block], now: now), 3)
    }

    func testDaysTaggedAheadOfTodayDoNotCount() {
        XCTAssertEqual(ReviewPrompt.loggedDays(events: [event(0), event(3)], blocks: [], now: now), 1)
    }

    func testTheRecordSurvivesARoundTrip() {
        XCTAssertNil(ReviewPrompt.lastAsk(in: defaults))
        ReviewPrompt.recordAsk(version: "2.4", now: now, in: defaults)
        XCTAssertEqual(ReviewPrompt.lastAsk(in: defaults), .init(version: "2.4", date: now))
    }
}
