import XCTest
@testable import RhythmX

final class CalendarMonthModelTests: XCTestCase {
    private func cal(firstWeekday: Int = 1) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = firstWeekday
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ c: Calendar) -> Date {
        c.date(from: DateComponents(year: y, month: m, day: d))!
    }

    func testOctober2026StartsThursday() {
        let c = cal()
        let cells = CalendarMonthModel(containing: date(2026, 10, 9, c), calendar: c).cells
        XCTAssertEqual(cells.count, 35)
        XCTAssertEqual(cells.prefix(4).compactMap { $0 }.count, 0, "4 leading blanks")
        XCTAssertEqual(cells[4]?.number, 1)
        XCTAssertEqual(cells.compactMap { $0 }.count, 31)
    }

    func testFebruary2026StartsSundayHasExactlyFourRows() {
        let c = cal()
        let cells = CalendarMonthModel(containing: date(2026, 2, 14, c), calendar: c).cells
        XCTAssertEqual(cells.count, 28)
        XCTAssertEqual(cells.first??.number, 1)
    }

    func testAugust2026NeedsSixRows() {
        let c = cal()
        let cells = CalendarMonthModel(containing: date(2026, 8, 1, c), calendar: c).cells
        XCTAssertEqual(cells.count, 42)
        XCTAssertEqual(cells[6]?.number, 1)
    }

    func testMondayFirstShiftsLeadingBlanks() {
        let c = cal(firstWeekday: 2)
        let cells = CalendarMonthModel(containing: date(2026, 10, 9, c), calendar: c).cells
        XCTAssertEqual(cells[3]?.number, 1)
        XCTAssertNil(cells[2])
    }

    func testAddingMonthsRollsOverYear() {
        let c = cal()
        let dec = CalendarMonthModel(containing: date(2026, 12, 20, c), calendar: c)
        let jan = dec.adding(months: 1)
        XCTAssertEqual(c.component(.year, from: jan.monthStart), 2027)
        XCTAssertEqual(c.component(.month, from: jan.monthStart), 1)
        let back = jan.adding(months: -1)
        XCTAssertEqual(c.component(.month, from: back.monthStart), 12)
    }

    func testWeekdaySymbolsRotateWithFirstWeekday() {
        XCTAssertEqual(CalendarMonthModel(containing: Date(), calendar: cal()).weekdaySymbols.count, 7)
        let mon = CalendarMonthModel(containing: Date(), calendar: cal(firstWeekday: 2)).weekdaySymbols
        XCTAssertEqual(mon.first, cal().veryShortStandaloneWeekdaySymbols[1])
    }

    func testPhaseLookupNilOnDayWithoutEvent() {
        let c = cal()
        let events = [Event(eventType: .ovulation, date: date(2026, 10, 9, c), note: "")]
        XCTAssertEqual(CalendarPhaseLookup.phase(on: date(2026, 10, 9, c), events: events, calendar: c), .ovulation)
        XCTAssertNil(CalendarPhaseLookup.phase(on: date(2026, 10, 10, c), events: events, calendar: c))
    }

    func testPredictedPeriodWindow() {
        let c = cal()
        let start = date(2026, 10, 24, c)
        XCTAssertTrue(CalendarPhaseLookup.isPredictedPeriod(date(2026, 10, 24, c), start: start, length: 5, calendar: c))
        XCTAssertTrue(CalendarPhaseLookup.isPredictedPeriod(date(2026, 10, 28, c), start: start, length: 5, calendar: c))
        XCTAssertFalse(CalendarPhaseLookup.isPredictedPeriod(date(2026, 10, 29, c), start: start, length: 5, calendar: c))
        XCTAssertFalse(CalendarPhaseLookup.isPredictedPeriod(date(2026, 10, 23, c), start: start, length: 5, calendar: c))
        XCTAssertFalse(CalendarPhaseLookup.isPredictedPeriod(date(2026, 10, 24, c), start: nil, length: 5, calendar: c))
    }

    // MARK: - Late period

    func testLateDayWithoutCarrierIsLuteal() {
        let c = Calendar.current
        let start = c.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let events = CycleGenerator.events(startDate: start, cycleLength: 28)
        let last = events.map(\.date).max()!
        let late = c.date(byAdding: .day, value: 3, to: last)!
        XCTAssertEqual(CalendarPhaseLookup.phase(on: late, events: events, today: late, calendar: c), .luteal)
        XCTAssertNil(CalendarPhaseLookup.phase(on: c.date(byAdding: .day, value: 1, to: late)!, events: events,
                                               today: late, calendar: c), "a future day is not late yet")
        XCTAssertNil(CalendarPhaseLookup.phase(on: late, events: events, calendar: c),
                     "without today, no late fallback")
    }

    func testPredictedPeriodNotPaintedInThePast() {
        let c = cal()
        let start = date(2026, 10, 24, c)
        let today = date(2026, 10, 26, c)
        XCTAssertFalse(CalendarPhaseLookup.isPredictedPeriod(date(2026, 10, 25, c), start: start, length: 5,
                                                             today: today, calendar: c))
        XCTAssertTrue(CalendarPhaseLookup.isPredictedPeriod(date(2026, 10, 26, c), start: start, length: 5,
                                                            today: today, calendar: c))
        XCTAssertTrue(CalendarPhaseLookup.isPredictedPeriod(date(2026, 10, 28, c), start: start, length: 5,
                                                            today: today, calendar: c))
    }

    // MARK: - Finished cycles

    private let local = Calendar.current

    private func october(_ day: Int) -> Date { local.date(from: DateComponents(year: 2026, month: 10, day: day))! }

    private func block(_ events: [Event]) -> ArchivedDataBlock {
        ArchivedDataBlock(date: october(1), groupedEvents: Dictionary(grouping: events, by: \.eventType)
            .map { .init(eventType: $0.key, events: $0.value) })
    }

    func testPastMonthShowsTheFinishedCycle() {
        let past = block(CycleGenerator.events(startDate: october(3), cycleLength: 28))
        let running = CycleGenerator.events(startDate: october(31), cycleLength: 28)
        let phases = CalendarPhaseLookup.calendarPhases(events: running, archivedBlocks: [past], today: october(33))
        XCTAssertNil(phases[october(2)])
        XCTAssertEqual(phases[october(3)], .menstrual)
        XCTAssertEqual(phases[october(30)], .luteal)
        XCTAssertEqual(phases[october(31)], .menstrual, "the running cycle")
    }

    func testTagOnlyDaysHaveNoPhase() {
        let kept = block([Event(eventType: .luteal, date: october(5), note: "", tags: "Mood:Calm")])
        XCTAssertTrue(CalendarPhaseLookup.calendarPhases(events: [], archivedBlocks: [kept], today: october(20)).isEmpty)
    }

    func testLateDaysReadLutealThroughToday() {
        let running = CycleGenerator.events(startDate: october(1), cycleLength: 28)
        let phases = CalendarPhaseLookup.calendarPhases(events: running, archivedBlocks: [], today: october(31))
        XCTAssertEqual(phases[october(31)], .luteal)
        XCTAssertNil(phases[october(32)])
    }

    func testUntaggedLateDaysOfAFinishedCycleReadLuteal() {
        let past = block(CycleGenerator.events(startDate: october(1), cycleLength: 28))
        let running = CycleGenerator.events(startDate: october(34), cycleLength: 28)
        let phases = CalendarPhaseLookup.calendarPhases(events: running, archivedBlocks: [past], today: october(40))
        XCTAssertEqual(phases[october(30)], .luteal)
        XCTAssertEqual(phases[october(33)], .luteal)
        XCTAssertEqual(phases[october(34)], .menstrual)
    }

    func testTheNewestFinishedCycleHasNoLateDaysWithoutARunningOne() {
        let past = block(CycleGenerator.events(startDate: october(1), cycleLength: 28))
        XCTAssertNil(CalendarPhaseLookup.calendarPhases(events: [], archivedBlocks: [past], today: october(40))[october(30)])
    }

    /// An unlogged period, a deleted Past cycle or time in Menopause mode is not a late period.
    func testAGapTooLongForOneCycleStaysEmpty() {
        let past = block(CycleGenerator.events(startDate: october(1), cycleLength: 28))
        let running = CycleGenerator.events(startDate: october(57), cycleLength: 28)
        let phases = CalendarPhaseLookup.calendarPhases(events: running, archivedBlocks: [past], today: october(60))
        XCTAssertEqual(phases[october(28)], .luteal)
        XCTAssertNil(phases[october(29)])
        XCTAssertNil(phases[october(56)])
        XCTAssertEqual(phases[october(57)], .menstrual)
    }
}
