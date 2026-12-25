import XCTest
@testable import RhythmX

/// The numbers are the worked examples in docs/research/cycle-forecast-research.md, section 3. Day 0 is the first
/// day of the running cycle.
@MainActor
final class CycleForecastTests: XCTestCase {
    private let calendar = Calendar.current
    private let anchor = Calendar.current.date(from: DateComponents(year: 2024, month: 6, day: 1))!

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: anchor)! }
    private func offset(_ date: Date) -> Int { calendar.dateComponents([.day], from: anchor, to: date).day! }

    private func block(_ events: [Event]) -> ArchivedDataBlock {
        ArchivedDataBlock(date: events[0].date, groupedEvents: Dictionary(grouping: events, by: \.eventType)
            .map { .init(eventType: $0.key, events: $0.value) })
    }

    /// Finished cycles of `lengths`, oldest first, ending where the running one (`running` days) starts.
    private func forecast(_ lengths: [Int], running: Int, today: Int = 3, chosenLength: Int? = nil) -> CycleForecast? {
        var start = -lengths.reduce(0, +)
        var blocks: [ArchivedDataBlock] = []
        for length in lengths {
            blocks.append(block(CycleGenerator.events(startDate: day(start), cycleLength: length)))
            start += length
        }
        return CycleForecast.make(events: CycleGenerator.events(startDate: day(0), cycleLength: running), archivedBlocks: blocks,
                                  today: day(today), chosenLength: chosenLength)
    }

    private func starts(_ forecast: CycleForecast) -> [Int] { forecast.periods.map { offset($0.start) } }
    private func spreads(_ forecast: CycleForecast) -> [Int] { forecast.periods.map(\.spread) }
    private func windows(_ forecast: CycleForecast) -> [[Int]] {
        forecast.periods.map { $0.fertile.map { [offset($0.lowerBound), offset($0.upperBound)] } ?? [] }
    }

    func testShortRegularCycles() throws {
        let result = try XCTUnwrap(forecast([21, 20, 22, 21, 21, 22], running: 21))
        XCTAssertEqual(starts(result), [21, 42, 63])
        XCTAssertEqual(spreads(result), [1, 2, 2])
        XCTAssertEqual(windows(result), [[24, 31], [45, 52], [66, 73]], "cycle days 25 to 32 and 46 to 53")
        XCTAssertFalse(result.isTooVariable)
    }

    func testTypicalCycles() throws {
        let result = try XCTUnwrap(forecast([27, 29, 28, 30, 28, 26], running: 28))
        XCTAssertEqual(starts(result), [28, 56, 84])
        XCTAssertEqual(spreads(result), [2, 3, 3])
        XCTAssertEqual(windows(result), [[37, 44], [65, 72], [93, 100]])
    }

    func testLongRegularCycles() throws {
        let result = try XCTUnwrap(forecast([34, 36, 35, 37, 33, 35], running: 35))
        XCTAssertEqual(starts(result), [35, 70, 105])
        XCTAssertEqual(spreads(result), [2, 3, 3])
        XCTAssertEqual(windows(result).first, [50, 57])
    }

    func testVeryDifferentCyclesGiveOnePeriodAndNoWindow() throws {
        for lengths in [[31, 39, 30, 27, 34, 26], [24, 28, 35]] {
            let result = try XCTUnwrap(forecast(lengths, running: 30))
            XCTAssertTrue(result.isTooVariable, "\(lengths)")
            XCTAssertEqual(starts(result), [30])
            XCTAssertEqual(spreads(result), [7])
            XCTAssertEqual(windows(result), [[]])
        }
    }

    func testOneFinishedCycle() throws {
        let result = try XCTUnwrap(forecast([35], running: 32))
        XCTAssertEqual(starts(result), [32, 64, 96])
        XCTAssertEqual(spreads(result), [5, 6, 7])
        XCTAssertFalse(windows(result).contains([]))
    }

    func testTwoVeryDifferentCyclesAreNotCalledTooVariable() throws {
        let result = try XCTUnwrap(forecast([22, 40], running: 30))
        XCTAssertFalse(result.isTooVariable)
        XCTAssertEqual(result.periods.count, 3)
        XCTAssertEqual(spreads(result).first, 4)
    }

    func testNoHistory() throws {
        let result = try XCTUnwrap(forecast([], running: 28))
        XCTAssertEqual(starts(result), [28, 56, 84])
        XCTAssertEqual(spreads(result), [7, 7, 7])
        XCTAssertFalse(windows(result).contains([]))
        let given = try XCTUnwrap(forecast([], running: 33, chosenLength: 33))
        XCTAssertEqual(spreads(given), [5, 7, 7])
        XCTAssertEqual(starts(given), [33, 66, 99], "the length she gave, until a cycle is finished")
    }

    /// The length of the running cycle moves the first period only; the later ones keep her usual length.
    func testLaterPeriodsUseHerUsualLength() throws {
        XCTAssertEqual(starts(try XCTUnwrap(forecast([28, 28, 28], running: 33))), [33, 61, 89])
    }

    func testLongCyclesHaveNoWindow() throws {
        let result = try XCTUnwrap(forecast([45, 44, 46], running: 45))
        XCTAssertEqual(result.periods.count, 3)
        XCTAssertEqual(windows(result), [[], [], []])
    }

    func testALatePeriodLeavesOnlyTheFirst() throws {
        XCTAssertEqual(forecast([28, 28, 28], running: 28, today: 28)?.periods.count, 3, "the expected day itself is not late")
        let late = try XCTUnwrap(forecast([28, 28, 28], running: 28, today: 30))
        XCTAssertEqual(starts(late), [28])
        XCTAssertEqual(windows(late), [[]])
        XCTAssertNil(late.mark(on: day(29)), "nothing before today")
        XCTAssertEqual(late.mark(on: day(30)), .period)
    }

    func testNothingToForecastFrom() {
        XCTAssertNil(CycleForecast.make(events: [], archivedBlocks: [], today: day(0)))
        let menopause = Event(eventType: .luteal, date: day(0), note: "", tags: "Menopause:Hot Flashes", mode: .menopause)
        XCTAssertNil(CycleForecast.make(events: [menopause], archivedBlocks: [], today: day(0)))
    }

    func testAFinishedCycleAloneIsEnough() throws {
        let cycle = block(CycleGenerator.events(startDate: day(0), cycleLength: 29))
        let result = try XCTUnwrap(CycleForecast.make(events: [], archivedBlocks: [cycle], today: day(10)))
        XCTAssertEqual(starts(result), [29, 58, 87])
    }

    func testPeriodLengthIsHerMedian() throws {
        XCTAssertEqual(forecast([28, 28, 28], running: 28)?.periods.first?.days, 5)
        func cycle(_ start: Int, periodDays: Int) -> [Event] {
            CycleGenerator.events(startDate: day(start), cycleLength: 28).filter { $0.eventType != .menstrual || offset($0.date) < start + periodDays }
        }
        let result = try XCTUnwrap(CycleForecast.make(events: cycle(0, periodDays: 5),
                                                      archivedBlocks: [block(cycle(-28, periodDays: 3)), block(cycle(-56, periodDays: 3))], today: day(3)))
        XCTAssertEqual(result.periods.first?.days, 3)
    }

    func testMarksAroundAPeriod() throws {
        let result = try XCTUnwrap(forecast([27, 29, 28, 30, 28, 26], running: 28))
        XCTAssertEqual((25...35).map { result.mark(on: day($0)) },
                       [nil, .shift, .shift, .period, .period, .period, .period, .period, .shift, .shift, nil])
        XCTAssertEqual(result.mark(on: day(37)), .fertile)
        XCTAssertEqual(result.mark(on: day(44)), .fertile)
        XCTAssertNil(result.mark(on: day(45)))
        XCTAssertEqual(result.mark(on: calendar.date(byAdding: .hour, value: 19, to: day(28))!), .period, "any time of the day")
    }

    /// 21-day cycles without history: the band of the first period runs into its own fertile window.
    func testFertileWinsOverShift() throws {
        let result = try XCTUnwrap(forecast([21], running: 21))
        let window = try XCTUnwrap(result.periods.first?.fertile)
        let bandEnd = try XCTUnwrap(result.periods.first.map { offset($0.start) + $0.days + $0.spread - 1 })
        XCTAssertLessThanOrEqual(offset(window.lowerBound), bandEnd, "the two overlap in this example")
        XCTAssertEqual(result.mark(on: window.lowerBound), .fertile)
    }

    func testLinesForTheDayPanel() throws {
        let result = try XCTUnwrap(forecast([27, 29, 28, 30, 28, 26], running: 28))
        XCTAssertEqual(result.line(for: day(28)), "Period likely")
        XCTAssertEqual(result.line(for: day(26)), "Period could start")
        XCTAssertEqual(result.line(for: day(34)), "Period could run this late", "too late for a start")
        XCTAssertEqual(result.line(for: day(37)), "Estimated fertile window. Could be earlier or later by about 5 days.",
                       "the next period's 3 days and 2 more")
        XCTAssertNil(result.line(for: day(50)))
        XCTAssertNil(result.line(for: day(1)), "the past")
        XCTAssertNil(result.note)
        XCTAssertEqual(forecast([24, 28, 35], running: 28)?.note, "Your cycles vary, so later dates are hard to estimate.")
    }
}
