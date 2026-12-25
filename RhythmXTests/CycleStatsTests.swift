import XCTest
@testable import RhythmX

@MainActor
final class CycleStatsTests: XCTestCase {
    private let anchor = Calendar.current.date(from: DateComponents(year: 2024, month: 1, day: 1))!

    private func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: anchor)!
    }

    private func vm(events: [Event] = [], blocks: [ArchivedDataBlock] = []) -> InsightsViewModel {
        InsightsViewModel(events: events, archivedBlocks: blocks, appSettings: AppSettings())
    }

    private func block(length: Int, start: Date) -> ArchivedDataBlock {
        let events = CycleGenerator.events(startDate: start, cycleLength: length)
        let grouped = Dictionary(grouping: events, by: { $0.eventType })
            .map { ArchivedDataBlock.PhaseEvents(eventType: $0.key, events: $0.value) }
        return ArchivedDataBlock(date: start, groupedEvents: grouped)
    }

    func testNoDataGivesAllNil() {
        let s = vm().cycleStats(today: anchor)
        XCTAssertNil(s.averageCycleLength)
        XCTAssertNil(s.averagePeriodLength)
        XCTAssertNil(s.currentCycleDay)
        XCTAssertNil(s.currentPhase)
        XCTAssertNil(s.nextPeriodEstimate)
    }

    func testCurrentCycleMidOvulation() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = vm(events: events).cycleStats(today: day(13))
        XCTAssertEqual(s.currentCycleDay, 14)
        XCTAssertEqual(s.currentPhase, .ovulation)
        XCTAssertEqual(s.averageCycleLength, 28)
        XCTAssertEqual(s.averagePeriodLength, 5)
        XCTAssertEqual(s.nextPeriodEstimate, day(28))
    }

    func testTodayBeforeCycleStartHasNoDay() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = vm(events: events).cycleStats(today: day(-3))
        XCTAssertNil(s.currentCycleDay)
        XCTAssertNil(s.currentPhase)
    }

    func testTodayAfterCycleEndStaysLutealAndKeepsEstimate() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = vm(events: events).cycleStats(today: day(40))
        XCTAssertEqual(s.currentCycleDay, 41)
        XCTAssertEqual(s.currentPhase, .luteal)
        XCTAssertEqual(s.nextPeriodEstimate, day(28))
    }

    // MARK: - Late period

    func testLateDayIsLutealWithItsCycleDay() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = vm(events: events).cycleStats(today: day(29))
        XCTAssertEqual(s.currentCycleDay, 30)
        XCTAssertEqual(s.currentPhase, .luteal)
        XCTAssertEqual(s.nextPeriodEstimate, day(28), "the estimate stays on the generated cycle, so the period reads late")
        XCTAssertEqual(s.averageCycleLength, 28)
    }

    func testLateCarrierDoesNotMoveTheEstimateOrTheLength() {
        var events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        events.append(Event(eventType: .luteal, date: day(29), note: Event.lateDayNote, tags: "Symptom:Cramps", mode: .cycle))
        events.append(Event(eventType: .luteal, date: day(30), note: Event.lateDayNote, tags: "Mood:Calm", mode: .planning))
        let s = vm(events: events).cycleStats(today: day(30))
        XCTAssertEqual(s.currentCycleDay, 31)
        XCTAssertEqual(s.currentPhase, .luteal)
        XCTAssertEqual(s.nextPeriodEstimate, day(28))
        XCTAssertEqual(s.averageCycleLength, 28)
    }

    func testLateDaysStopAtTheCap() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let last = vm(events: events).cycleStats(today: day(27 + Event.maxLateDays))
        XCTAssertEqual(last.currentCycleDay, 28 + Event.maxLateDays)
        XCTAssertEqual(last.currentPhase, .luteal)
        let beyond = vm(events: events).cycleStats(today: day(28 + Event.maxLateDays))
        XCTAssertNil(beyond.currentCycleDay)
        XCTAssertNil(beyond.currentPhase)
        XCTAssertEqual(beyond.nextPeriodEstimate, day(28))
    }

    func testArchivedCycleCountsItsLateDays() {
        var events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        events.append(Event(eventType: .luteal, date: day(29), note: Event.lateDayNote, tags: "Symptom:Cramps", mode: .cycle))
        events.append(Event(eventType: .luteal, date: day(30), note: Event.lateDayNote, tags: "Mood:Calm", mode: .cycle))
        let plan = PeriodStartPlan.make(events: events, start: day(31), cycleLength: 28)
        XCTAssertEqual(plan.archive.filter(\.isLateCarrier).count, 2, "tagged late days go to the finished cycle")
        XCTAssertFalse(plan.events.contains { $0.isLateCarrier })
        let grouped = Dictionary(grouping: plan.archive, by: { $0.eventType })
            .map { ArchivedDataBlock.PhaseEvents(eventType: $0.key, events: $0.value) }
        let archived = ArchivedDataBlock(date: anchor, groupedEvents: grouped)
        XCTAssertEqual(vm(blocks: [archived]).cycleStats(today: day(31)).averageCycleLength, 30, "31 and a typical 29")
        XCTAssertEqual(CycleLength.finished(events: [], blocks: [archived]), [31],
                       "the finished cycle really lasted 31 days")
    }

    func testAveragesFromArchivesWhenNoCurrentCycle() {
        let blocks = [block(length: 28, start: day(-60)), block(length: 30, start: day(-30))]
        let s = vm(blocks: blocks).cycleStats(today: anchor)
        XCTAssertEqual(s.averageCycleLength, 30, "two 30-day cycles, start to start, and a typical 29")
        XCTAssertEqual(s.averagePeriodLength, 5)
        XCTAssertNil(s.currentCycleDay)
        XCTAssertNotNil(s.nextPeriodEstimate)
    }

    func testShortestCycleLength20() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 20)
        let s = vm(events: events).cycleStats(today: day(19))
        XCTAssertEqual(s.currentCycleDay, 20)
        XCTAssertEqual(s.currentPhase, .luteal)
        XCTAssertEqual(s.nextPeriodEstimate, day(20))
    }
}
