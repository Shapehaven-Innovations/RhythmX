import XCTest
@testable import RhythmX

@MainActor
final class CycleLengthTests: XCTestCase {
    private let anchor = Calendar.current.date(from: DateComponents(year: 2024, month: 1, day: 1))!

    private func day(_ offset: Int) -> Date { Calendar.current.date(byAdding: .day, value: offset, to: anchor)! }

    private func block(_ events: [Event]) -> ArchivedDataBlock {
        ArchivedDataBlock(date: anchor, groupedEvents: Dictionary(grouping: events, by: \.eventType)
            .map { .init(eventType: $0.key, events: $0.value) })
    }

    private func cycle(from offset: Int, length: Int = 28) -> [Event] {
        CycleGenerator.events(startDate: day(offset), cycleLength: length)
    }

    func testUsualLength() {
        XCTAssertNil(CycleLength.expected([]))
        XCTAssertEqual(CycleLength.expected([33]), 31, "one cycle is averaged with a 29-day one")
        XCTAssertEqual(CycleLength.expected([26, 27]), 27)
        XCTAssertEqual(CycleLength.expected([27, 29, 28, 30, 28, 26]), 28)
        XCTAssertEqual(CycleLength.expected([28, 28, 29, 29]), 29, "half rounds up")
        XCTAssertEqual(CycleLength.expected([28, 29, 58, 28]), 28, "a doubled length is an unlogged period")
    }

    func testUsableLengths() {
        XCTAssertEqual(CycleLength.usable([14, 91, 28]), [28])
        XCTAssertEqual(CycleLength.usable([40, 28, 28, 28, 29, 29, 29]), [28, 28, 28, 29, 29, 29], "the newest six")
        XCTAssertEqual(CycleLength.usable([57]), [], "too few cycles to tell a long one from an unlogged period")
        XCTAssertEqual(CycleLength.usable([50, 52, 49]), [50, 52, 49], "long cycles that repeat are hers")
    }

    /// 28 stored days, no tags on the late ones, and the next period 33 days after the start.
    func testALateCycleWithoutTagsKeepsItsRealLength() {
        XCTAssertEqual(CycleLength.finished(events: cycle(from: 33), blocks: [block(cycle(from: 0))]), [33])
        XCTAssertEqual(CycleLength.finished(events: cycle(from: 61), blocks: [block(cycle(from: 33)), block(cycle(from: 0))]),
                       [33, 28], "oldest first, whatever the stored order")
    }

    func testTheNewestCycleUsesItsStoredDaysWithoutARunningOne() {
        XCTAssertEqual(CycleLength.finished(events: [], blocks: [block(cycle(from: 0)), block(cycle(from: 30, length: 31))]), [30, 31])
    }

    func testATagOnlyBlockIsNoCycle() {
        let tagged = Event(eventType: .luteal, date: day(3), note: "", tags: "Mood:Calm")
        XCTAssertEqual(CycleLength.finished(events: [], blocks: [block([tagged])]), [])
        XCTAssertEqual(CycleLength.finished(events: cycle(from: 28), blocks: [block([tagged]), block(cycle(from: 0))]), [28])
    }

    func testEveryScreenUsesTheSameLength() {
        let today = Calendar.current.startOfDay(for: Date())
        func back(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: -days, to: today)! }
        func events(_ days: Int) -> [Event] { CycleGenerator.events(startDate: back(days), cycleLength: 28) }
        // Starts 124, 94, 63 and 31 days ago: 30, 31 and 32 days, all stored as 28.
        let blocks = [events(124), events(94), events(63)].map(block)
        let running = events(31)
        let stats = InsightsViewModel(events: running, archivedBlocks: blocks, appSettings: AppSettings()).cycleStats(today: today)
        XCTAssertEqual(stats.averageCycleLength, 31)
        XCTAssertEqual(PhaseWidgetSnapshot.make(events: running, archived: blocks, today: today).averageCycleLength, 31)
        // The period that starts today finishes a fourth cycle: 30, 31, 32, 31.
        XCTAssertEqual(PeriodStartPlan.defaultCycleLength(events: running, blocks: blocks, start: today, today: today), 31)
        XCTAssertEqual(CyclePredictionService.predictedStartDate(from: blocks).map(Calendar.current.startOfDay),
                       Calendar.current.date(byAdding: .day, value: 30, to: back(63)), "30, 31 and the 28 stored days")
    }
}
