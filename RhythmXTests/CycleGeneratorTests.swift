import XCTest
@testable import RhythmX

final class CycleGeneratorTests: XCTestCase {
    private let anchor = Calendar.current.date(from: DateComponents(year: 2024, month: 1, day: 1))!

    func testDayCountsFor28() {
        let c = CycleGenerator.dayCounts(cycleLength: 28)
        XCTAssertEqual(c[.menstrual], 5)
        XCTAssertEqual(c[.follicular], 9)
        XCTAssertEqual(c[.ovulation], 3)
        XCTAssertEqual(c[.luteal], 11)
    }

    func testDayCountsSumToLengthAtExtremes() {
        for length in [20, 28, 40] {
            let total = CycleGenerator.dayCounts(cycleLength: length).values.reduce(0, +)
            XCTAssertEqual(total, length, "length \(length)")
        }
        XCTAssertEqual(CycleGenerator.dayCounts(cycleLength: 20)[.luteal], 10)
        XCTAssertEqual(CycleGenerator.dayCounts(cycleLength: 40)[.luteal], 12)
    }

    func testEventsHaveOnePerDayInOrderWithNotes() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        XCTAssertEqual(events.count, 28)
        XCTAssertEqual(events.first?.eventType, .menstrual)
        XCTAssertEqual(events.first?.note, "Menstrual day 1")
        XCTAssertEqual(events.last?.eventType, .luteal)
        XCTAssertEqual(events.last?.note, "Luteal day 28")
        let last = Calendar.current.date(byAdding: .day, value: 27, to: anchor)!
        XCTAssertEqual(events.last?.date, last)
    }

    // MARK: - Ovulation counted back from the next period

    func testOvulationIsCountedBackFromTheNextPeriod() {
        XCTAssertEqual([21, 28, 35].map(CycleGenerator.ovulationDay), [10, 16, 22])
        for length in 20...45 {
            let ranges = CycleGenerator.phaseRanges(cycleLength: length)
            XCTAssertEqual(ranges.flatMap { Array($0.1) }, Array(0..<length), "every day once, length \(length)")
            let day = CycleGenerator.ovulationDay(cycleLength: length)
            XCTAssertEqual(ranges[2].1, (day - 2)..<(day + 1), "the day before to the day after")
        }
    }

    private func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n - 1, to: anchor)! }

    /// The layout every version up to 2.4 saved: ovulation on days 14 to 16.
    private func oldLayout(length: Int) -> [Event] {
        (1...length).map { n in
            let phase: Event.EventType = n <= 5 ? .menstrual : n <= 13 ? .follicular : n <= 16 ? .ovulation : .luteal
            return Event(eventType: phase, date: day(n), note: "\(phase.rawValue.capitalized) day \(n)")
        }
    }

    func testRephasingKeepsIdsTagsAndPeriodDays() {
        var old = oldLayout(length: 35)
        old[14].tags = "Symptom:Cramps"
        old[14].tagIntensity = ["Symptom:Cramps": 3]
        old[21].tags = "Mood:Calm"
        old.append(Event(eventType: .luteal, date: day(37), note: Event.lateDayNote, tags: "Mood:Tired"))
        old.append(Event(eventType: .follicular, date: day(20), note: "", tags: "Menopause:Hot Flashes", mode: .menopause))
        let new = CycleGenerator.rephased(old)
        XCTAssertEqual(new.map(\.id), old.map(\.id))
        XCTAssertEqual(new.map(\.date), old.map(\.date))
        XCTAssertEqual(new.map(\.tags), old.map(\.tags))
        XCTAssertEqual(new[14].tagIntensity, ["Symptom:Cramps": 3])
        XCTAssertEqual(new.indices.filter { new[$0].eventType == .ovulation }, [20, 21, 22], "one ovulation phase, days 21 to 23")
        XCTAssertEqual(new[14].note, "Follicular day 15")
        XCTAssertEqual(new.prefix(5).map(\.eventType), Array(repeating: .menstrual, count: 5))
        XCTAssertEqual(new[35].eventType, .luteal)
        XCTAssertEqual(new[36].eventType, .follicular, "Menopause entries stay as they are")
        XCTAssertEqual(CycleGenerator.rephased(new).map(\.eventType), new.map(\.eventType))
    }

    func testRephasingLeavesMoreThanOneCycleAlone() {
        let next = CycleGenerator.events(startDate: day(36), cycleLength: 28)
        let both = oldLayout(length: 35) + next
        XCTAssertEqual(CycleGenerator.rephased(both).map(\.eventType), both.map(\.eventType))
    }

    /// A finished cycle in the old layout: luteal days 17 and 23 stay apart when placed in a cycle of 28 days.
    func testOldCyclesKeepTheirPlacement() throws {
        var old = oldLayout(length: 35)
        old[16].tags = "Symptom:Bloating"
        old[22].tags = "Symptom:Bloating"
        let block = ArchivedDataBlock(date: day(35), groupedEvents: Dictionary(grouping: old, by: \.eventType)
            .map { .init(eventType: $0.key, events: $0.value) })
        let history = CycleHistory.make(events: CycleGenerator.events(startDate: day(36), cycleLength: 28), archivedBlocks: [block])
        let days = history.days(for: TagPick(category: .symptom, value: "Bloating"), inCycleOf: 28)
        XCTAssertEqual(days.count, 2, "\(days)")
        XCTAssertEqual(days.first, 18, "the first luteal day stays the first luteal day")
    }
}
