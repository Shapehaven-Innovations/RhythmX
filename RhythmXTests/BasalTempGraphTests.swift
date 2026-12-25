import XCTest
@testable import RhythmX

final class BasalTempGraphTests: XCTestCase {
    private let calendar = Calendar.current
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 9))!
    private func day(_ offset: Int) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .day, value: offset, to: now)!)
    }
    private func event(_ offset: Int, _ tags: String) -> Event {
        Event(eventType: .luteal, date: day(offset), note: "", tags: tags)
    }
    private func temp(_ offset: Int, _ value: Double) -> PlanningInsights.TempPoint {
        PlanningInsights.TempPoint(date: day(offset), value: value)
    }

    func testEmpty() {
        let graph = BasalTempGraph.make(events: [], temperatures: [], today: now)
        XCTAssertTrue(graph.isEmpty)
        XCTAssertNil(graph.dateRange)
    }

    func testOneExactReadingPerDayTheLastOne() {
        let graph = BasalTempGraph.make(events: [], temperatures: [temp(-1, 97.4), temp(-1, 97.6), temp(0, 97.9)], today: now)
        XCTAssertEqual(graph.readings.map(\.value), [97.6, 97.9])
    }

    func testLevelTagsIncludingElevated() {
        let events = [event(-3, "Basal Temp:Low BBT"), event(-2, "Basal Temp:Medium BBT, Mood:Calm"),
                      event(-1, "Basal Temp:High BBT"), event(0, "Basal Temp:Elevated BBT")]
        let graph = BasalTempGraph.make(events: events, temperatures: [], today: now)
        XCTAssertEqual(graph.levels.map(\.level), [.low, .medium, .high, .high])
    }

    func testAnExactReadingWinsOverALevelThatDay() {
        let graph = BasalTempGraph.make(events: [event(-1, "Basal Temp:High BBT"), event(0, "Basal Temp:Low BBT")],
                                        temperatures: [temp(0, 97.9)], today: now)
        XCTAssertEqual(graph.levels.map(\.date), [day(-1)])
        XCTAssertEqual(graph.dateRange, day(-1)...day(0))
    }

    func testOnlyTheCurrentCycleIsShown() {
        let events = [Event(eventType: .menstrual, date: day(-30), note: ""), event(-28, "Basal Temp:Low BBT"),
                      Event(eventType: .menstrual, date: day(-5), note: ""), event(-2, "Basal Temp:High BBT")]
        let graph = BasalTempGraph.make(events: events, temperatures: [temp(-29, 97.1), temp(-4, 97.5)], today: now)
        XCTAssertEqual(graph.readings.map(\.value), [97.5])
        XCTAssertEqual(graph.levels.map(\.date), [day(-2)])
    }

    func testWithNoCycleTheLastFiveWeeksShow() {
        let graph = BasalTempGraph.make(events: [], temperatures: [temp(-35, 97.1), temp(-34, 97.5)], today: now)
        XCTAssertEqual(graph.readings.map(\.value), [97.5])
    }

    func testTwoStoredLevelsShowTheHigher() {
        let graph = BasalTempGraph.make(events: [event(0, "Basal Temp:High BBT, Basal Temp:Low BBT")],
                                        temperatures: [], today: now)
        XCTAssertEqual(graph.levels.map(\.level), [.high])
    }

    // MARK: Last cycle and the higher days

    private func higher(_ values: [Double?]) -> BasalTempGraph.HigherDays? {
        BasalTempGraph.higherDays(values.enumerated().compactMap { index, value in value.map { temp(index, $0) } })
    }

    func testThreeReadingsAboveTheSixBeforeThemAreTheHigherDays() throws {
        let low = [36.4, 36.38, 36.45, 36.36, 36.4, 36.33]
        let stretch = try XCTUnwrap(higher(low + [36.52, 36.66, 36.7, 36.72]))
        XCTAssertEqual(stretch.first, day(6))
        XCTAssertEqual(stretch.last, day(9))
        XCTAssertEqual(stretch.days, 4)
        XCTAssertTrue(stretch.isOngoing)
        XCTAssertNil(higher(low + [36.52, 36.66]), "two days are not a rise")
        XCTAssertNil(higher(low + [36.46, 36.47, 36.48]), "too small a rise")
        XCTAssertNil(higher(low + [97.9, 97.9, 97.9]), "another scale is not a rise")
        XCTAssertNil(higher([36.4, 36.4, 36.4, 36.7, 36.7, 36.7]), "six lower readings come first")
        XCTAssertNil(higher(low + [36.7, nil, nil, 36.7, 36.7]), "the three days follow each other")
    }

    func testTheHigherDaysEndWhenTheTemperatureDrops() throws {
        let stretch = try XCTUnwrap(higher([97.4, 97.3, 97.4, 97.5, 97.3, 97.4, 97.9, 98.0, 98.1, 97.4, 97.3]))
        XCTAssertEqual(stretch.days, 3)
        XCTAssertFalse(stretch.isOngoing)
    }

    func testTheLastCycleIsLaidOverThisOneByDay() throws {
        let made = CycleFixture.make([28, 28], runningStart: day(-4), tags: [
            .init(cycle: 0, day: 3, raw: "Basal Temp:36.9"),
            .init(cycle: 1, day: 3, raw: "Basal Temp:36.4"), .init(cycle: 1, day: 5, raw: "Basal Temp:97.9"), .init(cycle: 2, day: 2, raw: "Basal Temp:36.5"),
        ])
        let previous = try XCTUnwrap(CycleHistory.make(events: made.events, archivedBlocks: made.blocks).cycles.last)
        // Day 3 is tagged, which wins over Health; day 4 comes from Health; day 5 is on another scale.
        let graph = BasalTempGraph.make(events: made.events, temperatures: [temp(-3, 36.5), temp(-30, 37.0), temp(-29, 36.45)], today: now,
                                        previousCycle: previous, expectedLength: 28)
        XCTAssertEqual(graph.previous, [temp(-2, 36.4), temp(-1, 36.45)])
        XCTAssertEqual(graph.cycle, BasalTempGraph.CycleSpan(start: day(-4), length: 28))
        let old = CycleHistory.Cycle(start: day(-90), length: 28, entries: previous.entries)
        XCTAssertTrue(BasalTempGraph.make(events: made.events, temperatures: [], today: now, previousCycle: old, expectedLength: 28).previous.isEmpty,
                      "only the cycle right before this one")
    }

    /// Logging a new period must not blank the card for someone who logs Low, Medium and High.
    func testLowMediumAndHighDaysOfTheLastCycleStayAfterANewPeriod() throws {
        let tagged = CycleFixture.make([28], runningStart: day(-27), tags: [
            .init(cycle: 1, day: 3, raw: "Basal Temp:Low BBT"), .init(cycle: 1, day: 5, raw: "Basal Temp:High BBT"),
            .init(cycle: 1, day: 6, raw: "Basal Temp:Medium BBT"), .init(cycle: 1, day: 6, raw: "Basal Temp:36.6"),
        ])
        let plan = PeriodStartPlan.make(events: tagged.events, start: now, cycleLength: 28)
        let archived = ArchivedDataBlock(date: now, groupedEvents: Dictionary(grouping: plan.archive, by: \.eventType)
            .map { .init(eventType: $0.key, events: $0.value) })
        let previous = try XCTUnwrap(CycleHistory.make(events: plan.events, archivedBlocks: tagged.blocks + [archived]).cycles.last)
        let graph = BasalTempGraph.make(events: plan.events, temperatures: [], today: now, previousCycle: previous, expectedLength: 28)
        XCTAssertTrue(graph.isEmpty, "nothing is logged in the new cycle yet")
        XCTAssertEqual(graph.previousLevels, [.init(date: day(2), level: .low), .init(date: day(4), level: .high)])
        XCTAssertEqual(graph.previous, [temp(5, 36.6)], "an exact reading wins over a level")
        XCTAssertEqual(graph.caption(includesHealth: false), "Nothing logged this cycle yet. Your last cycle stays on the graph to compare with.")
    }

    func testTheCaptionSaysOnlyWhatTheReadingsShow() {
        let days = BasalTempGraph.HigherDays(first: day(-3), last: day(0), days: 4, isOngoing: true)
        XCTAssertEqual(BasalTempGraph(readings: [], levels: [], higher: days).caption(includesHealth: false),
                       "Your temperature has stayed higher for 4 days. A rise like this usually follows ovulation.")
        XCTAssertEqual(BasalTempGraph(readings: [], levels: []).caption(includesHealth: false),
                       "This cycle. A sustained rise usually follows ovulation.")
        XCTAssertTrue(BasalTempGraph(readings: [], levels: [], higher: days).caption(includesHealth: true).hasSuffix("Includes readings from Apple Health."))
    }
}
