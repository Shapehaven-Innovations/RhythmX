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
}
