import XCTest
@testable import RhythmX

final class EnergyStoryTests: XCTestCase {
    private typealias Tag = CycleFixture.Tag
    private let calendar = Calendar.current
    private let today = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 9))!   // a Friday
    private let low = EnergyHistory.fatigue.raw
    private let high = EnergyHistory.increased.raw

    private func story(_ lengths: [Int], day: Int = 22, tags: [Tag] = [], sleep: (CycleHistory) -> [Date: TimeInterval] = { _ in [:] }) -> EnergyStory {
        let start = calendar.date(byAdding: .day, value: 1 - day, to: calendar.startOfDay(for: today))!
        let made = CycleFixture.make(lengths, runningStart: start, tags: tags)
        let history = CycleHistory.make(events: made.events, archivedBlocks: made.blocks)
        return EnergyStory.make(history: history, cycleDay: day, cycleLength: 28, sleep: sleep(history), today: today)
    }

    func testPhasesCountHighAndLowDays() {
        let story = story([28, 28, 28], tags: [Tag(cycle: 0, day: 8, raw: high), Tag(cycle: 1, day: 9, raw: high), Tag(cycle: 2, day: 9, raw: low),
                                               Tag(cycle: 0, day: 20, raw: low), Tag(cycle: 3, day: 20, raw: low)])
        XCTAssertEqual(story.phases.map(\.phase), Event.EventType.allCases)
        XCTAssertEqual(story.phases.map(\.high), [0, 2, 0, 0])
        XCTAssertEqual(story.phases.map(\.low), [0, 1, 0, 1], "the running cycle is left out")
        XCTAssertEqual(try XCTUnwrap(story.phases[1].share), 2.0 / 3, accuracy: 0.001)
        XCTAssertNil(story.phases[0].share, "nothing logged is not a full or an empty ring")
    }

    func testTheWeekAheadFollowsTheSameDaysOfHerCycles() {
        let story = story([28, 28, 28, 28], tags: (0..<4).map { Tag(cycle: $0, day: 26, raw: low) } + [Tag(cycle: 0, day: 23, raw: high)])
        XCTAssertEqual(story.week.count, 7)
        XCTAssertEqual(story.week.map(\.cycleDay), [22, 23, 24, 25, 26, 27, 28])
        XCTAssertEqual(story.week[4].level, 0, accuracy: 0.001)
        XCTAssertEqual(story.week[1].level, 0.625, accuracy: 0.001, "one cycle of four was high")
        XCTAssertEqual(story.weekLine, "Around day 26, this Tuesday, you logged low energy in all of your last 4 cycles.")
    }

    func testTheWeekGoesOnIntoTheNextCycle() {
        let story = story([28, 28, 28], day: 26, tags: (0..<3).map { Tag(cycle: $0, day: 2, raw: low) })
        XCTAssertEqual(story.week.map(\.cycleDay), [26, 27, 28, 1, 2, 3, 4])
        XCTAssertTrue(story.weekLine.contains("Around day 2, this Tuesday"), story.weekLine)
    }

    func testAWeekWithNothingLoggedOrOneCycleSaysSo() {
        XCTAssertEqual(story([28, 28, 28]).weekLine, "No energy tags around these days in your last 3 cycles.")
        XCTAssertEqual(story([28, 28, 28], tags: [Tag(cycle: 0, day: 24, raw: low)]).weekLine,
                       "None of these days was low or high in more than one of your last 3 cycles.")
    }

    func testTheDayThePeriodIsDueStartsTheNextCycle() {
        let story = story([28, 28, 28], day: 29, tags: (0..<3).map { Tag(cycle: $0, day: 2, raw: low) })
        XCTAssertEqual(story.week.map(\.cycleDay), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertTrue(story.weekStandsOut)
    }

    func testALatePeriodHasNoWeekAhead() {
        XCTAssertTrue(story([28, 28, 28], day: 30).week.isEmpty)
        XCTAssertTrue(story([28, 28, 28], day: 31, tags: [Tag(cycle: 0, day: 28, raw: low)]).week.isEmpty)
    }

    func testCompanionsAreCountedOnTheSameDaysAndStayPrivate() {
        var tags: [Tag] = []
        for cycle in 0..<3 {
            tags += [Tag(cycle: cycle, day: 2, raw: low), Tag(cycle: cycle, day: 2, raw: "Symptom:Flow", level: .heavy),
                     Tag(cycle: cycle, day: 2, raw: "Medication:Ibuprofen"), Tag(cycle: cycle, day: 2, raw: "Symptom:Typed by her"),
                     Tag(cycle: cycle, day: 2, raw: "Intimacy:Sex"), Tag(cycle: cycle, day: 9, raw: high), Tag(cycle: cycle, day: 9, raw: "Exercise:Run"),
                     Tag(cycle: cycle, day: 20, raw: "Exercise:Yoga")]
        }
        tags.append(Tag(cycle: 0, day: 2, raw: "Mood:Tired"))
        let rows = story([28, 28, 28], tags: tags).companions
        XCTAssertEqual(rows, [EnergyStory.Companion(label: "Heavy flow", low: 3, high: 0), EnergyStory.Companion(label: "Run", low: 0, high: 3)])
    }

    func testCompanionsStopAtSixWithBothSides() {
        let lows = ["Symptom:Poor Sleep", "Mood:Stressed", "Symptom:Headache", "Mood:Sad", "Symptom:Cramps"]
        let highs = ["Exercise:Run", "Exercise:Yoga", "Mood:Happy", "Mood:Calm"]
        var tags: [Tag] = []
        for cycle in 0..<3 {
            tags += [Tag(cycle: cycle, day: 2, raw: low), Tag(cycle: cycle, day: 9, raw: high)]
            tags += lows.map { Tag(cycle: cycle, day: 2, raw: $0) } + highs.map { Tag(cycle: cycle, day: 9, raw: $0) }
        }
        let rows = story([28, 28, 28], tags: tags).companions
        XCTAssertEqual(rows.count, EnergyStory.maxCompanions)
        XCTAssertEqual(rows.prefix(3).map(\.high), [0, 0, 0])
        XCTAssertEqual(rows.suffix(3).map(\.low), [0, 0, 0])
    }

    func testSleepIsTheNightThatEndedOnThatDayAndNeedsThreeNights() throws {
        let tags = (0..<3).flatMap { [Tag(cycle: $0, day: 20, raw: low), Tag(cycle: $0, day: 9, raw: high)] }
        func nights(_ history: CycleHistory, _ days: [Int: Double], cycles: Int = 3) -> [Date: TimeInterval] {
            var result: [Date: TimeInterval] = [:]
            for cycle in history.cycles.prefix(cycles) {
                for (day, hours) in days { result[calendar.date(byAdding: .day, value: day - 1, to: cycle.start)!] = hours * 3600 }
            }
            return result
        }
        let sleep = try XCTUnwrap(story([28, 28, 28], tags: tags) { nights($0, [20: 6, 9: 7.5]) }.sleep)
        XCTAssertEqual(try XCTUnwrap(sleep.low), 6, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(sleep.high), 7.5, accuracy: 0.001)
        XCTAssertNil(story([28, 28, 28], tags: tags) { nights($0, [20: 6, 9: 7.5], cycles: 2) }.sleep, "two nights are too few")
        XCTAssertNil(try XCTUnwrap(story([28, 28, 28], tags: tags) { nights($0, [20: 6]) }.sleep).high)
        XCTAssertNil(story([28, 28, 28], tags: tags).sleep, "reading sleep is off")
        XCTAssertEqual(EnergyStory.hoursText(6 + 5.0 / 60), "6h 05m")
        XCTAssertEqual(EnergyStory.hoursText(7.999), "8h 00m")
    }

    func testBelowThreeCyclesThereIsNoPattern() {
        let story = story([28, 28], tags: [Tag(cycle: 0, day: 23, raw: low), Tag(cycle: 1, day: 23, raw: low)])
        XCTAssertFalse(story.hasEnough)
        XCTAssertTrue(story.week.isEmpty)
        XCTAssertTrue(story.companions.isEmpty)
        XCTAssertNil(story.sleep)
    }

    func testLoggedTodayReadsEveryNameOfTheFeeling() {
        let events = [Event(eventType: .luteal, date: today, note: "", tags: "Mood:Tired")]
        XCTAssertTrue(EnergyStory.isLogged(EnergyHistory.fatigue, on: today, events: events))
        XCTAssertFalse(EnergyStory.isLogged(EnergyHistory.increased, on: today, events: events))
    }
}
