import XCTest
@testable import RhythmX

final class FlowInsightsTests: XCTestCase {

    private let calendar = Calendar.current
    private let origin = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_780_000_000))
    private let flow = FlowInsights.flowTag

    private func date(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: origin)! }

    private struct Tag {
        let cycle: Int
        let day: Int
        let raw: String
        var level: TagIntensity?
    }

    /// Finished cycles of these lengths, one archived block each, then a running cycle as the live events.
    private func data(_ lengths: [Int], tags: [Tag] = [], generated: Int = 28) -> (events: [Event], blocks: [ArchivedDataBlock]) {
        var groups: [[Event]] = []
        var start = 0
        for (index, length) in (lengths + [28]).enumerated() {
            // As the app does: a late cycle keeps its generated days, and nothing marks the late ones.
            var events = CycleGenerator.events(startDate: date(start), cycleLength: min(length, generated))
                .filter { $0.date < date(start + length) }
            for tag in tags where tag.cycle == index {
                let i = tag.day - 1
                events[i].tags = events[i].tags.isEmpty ? tag.raw : events[i].tags + ", \(tag.raw)"
                events[i].setIntensity(tag.level, for: tag.raw)
            }
            groups.append(events)
            start += length
        }
        let blocks = groups.dropLast().map { events in
            ArchivedDataBlock(date: events.last!.date, groupedEvents: Dictionary(grouping: events, by: \.eventType)
                .map { .init(eventType: $0.key, events: $0.value) })
        }
        return (groups.last!, Array(blocks))
    }

    private func insights(_ lengths: [Int], tags: [Tag] = []) -> FlowInsights {
        let made = data(lengths, tags: tags)
        return FlowInsights.make(events: made.events, archivedBlocks: made.blocks)
    }

    // MARK: Finished cycles

    func testLateCyclesHaveTheirRealLengthWithNothingLoggedOnTheLateDays() {
        XCTAssertEqual(insights([28, 41, 30]).cycles.map(\.length), [28, 41, 30])
    }

    func testOnlyTheLastSixFinishedCyclesCount() {
        XCTAssertEqual(insights([24, 25, 26, 27, 28, 29, 30]).cycles.map(\.length), [25, 26, 27, 28, 29, 30])
    }

    func testAPeriodLoggedByMistakeThenAgainIsOneStart() {
        let made = data([28, 20, 9, 28])
        // A corrected start leaves only its tagged days behind.
        let blocks = made.blocks.enumerated().map { index, block in
            index != 2 ? block : ArchivedDataBlock(date: block.date, groupedEvents: [
                .init(eventType: .menstrual, events: Array(block.groupedEvents.flatMap(\.events).filter { $0.eventType == .menstrual }.prefix(1))),
            ])
        }
        XCTAssertEqual(FlowInsights.make(events: made.events, archivedBlocks: blocks).cycles.map(\.length), [28, 29, 28])
    }

    func testAShortCycleSheConfirmedCounts() {
        XCTAssertEqual(insights([28, 28, 12]).cycles.map(\.length), [28, 28, 12], "every day of it was kept")
    }

    func testYearsOfHistoryAreReadQuickly() {
        let made = data(Array(repeating: 28, count: 130), tags: (0..<130).map { Tag(cycle: $0, day: 1, raw: flow, level: .heavy) })
        let start = Date()
        XCTAssertEqual(FlowInsights.make(events: made.events, archivedBlocks: made.blocks).cycles.count, 6)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.5)
    }

    func testAMenopauseStretchIsNotALongCycle() {
        let made = data([28, 120, 28])
        let entry = Event(eventType: .follicular, date: date(70), note: "", tags: "Menopause:Hot Flashes", mode: .menopause)
        let result = FlowInsights.make(events: made.events + [entry], archivedBlocks: made.blocks)
        XCTAssertEqual(result.cycles.map(\.length), [28, 28])
        let block = ArchivedDataBlock(date: date(80), groupedEvents: [.init(eventType: .follicular, events: [entry])], mode: .menopause)
        XCTAssertEqual(FlowInsights.make(events: made.events, archivedBlocks: made.blocks + [block]).cycles.count, 2)
    }

    // MARK: Flow

    private func heavy(_ cycle: Int, days: ClosedRange<Int>) -> [Tag] {
        days.map { Tag(cycle: cycle, day: $0, raw: flow, level: .heavy) }
    }

    func testHeavyNeedsTwoDaysInTwoCycles() {
        XCTAssertEqual(insights([28, 28, 28], tags: heavy(0, days: 1...3)).worthALook, [], "one cycle")
        let single = insights([28, 28, 28], tags: heavy(0, days: 1...2) + heavy(1, days: 2...2))
        XCTAssertEqual(single.worthALook, [], "the second cycle has only one heavy day")
        XCTAssertEqual(single.summary, "You marked Heavy in 2 of your last 3 cycles.", "still a plain fact")
        let two = insights([28, 28, 28], tags: heavy(0, days: 1...2) + heavy(2, days: 1...2))
        XCTAssertEqual(two.worthALook, [.heavy])
        XCTAssertEqual(two.summary, "You marked Heavy in 2 of your last 3 cycles.")
    }

    func testMediumIsNeverCounted() {
        let tags = (0..<3).map { Tag(cycle: $0, day: 2, raw: flow, level: .medium) }
        let result = insights([28, 28, 28], tags: tags)
        XCTAssertEqual(result.heavyDays + result.lightDays, 0)
        XCTAssertEqual(result.worthALook, [])
    }

    func testLightNeedsTwoCyclesWithNothingButLight() {
        let light = (0..<2).map { Tag(cycle: $0, day: 1, raw: flow, level: .light) }
        XCTAssertEqual(insights([28, 28, 28], tags: light).worthALook, [.light])
        let medium = Tag(cycle: 1, day: 2, raw: flow, level: .medium)
        XCTAssertEqual(insights([28, 28, 28], tags: light + [medium]).worthALook, [])
    }

    func testFlowLateInACycleIsNotThatPeriod() {
        let tags = (0..<3).map { Tag(cycle: $0, day: 11, raw: flow, level: .heavy) }
        XCTAssertEqual(insights([28, 28, 28], tags: tags).heavyDays, 0)
    }

    // MARK: Lengths, on both sides of each limit

    func testLong() {
        XCTAssertEqual(insights([38, 38, 38]).worthALook, [])
        XCTAssertEqual(insights([39, 38, 38]).worthALook, [])
        XCTAssertEqual(insights([39, 39, 38]).worthALook, [.long])
    }

    func testOneGapOverNinetyDaysMayBeSkippedLogging() {
        XCTAssertFalse(insights([30, 90, 30]).worthALook.contains(.long))
        let gap = insights([30, 91, 30, 30])
        XCTAssertEqual(gap.worthALook, [.long], "the gap must not also read as irregular")
        XCTAssertTrue(gap.summary.contains("skipped logging"))
    }

    func testAGapDoesNotHideRepeatedLongCycles() {
        let text = insights([45, 46, 95, 47]).summary
        XCTAssertTrue(text.contains("3 of your last 4 cycles were over 38 days."), text)
        XCTAssertTrue(text.contains("One gap between periods was over 90 days."), text)
        XCTAssertFalse(text.contains("Ignore this"), text)
    }

    func testShort() {
        XCTAssertEqual(insights([24, 24, 24]).worthALook, [])
        XCTAssertEqual(insights([23, 24, 24]).worthALook, [])
        XCTAssertEqual(insights([23, 23, 24]).worthALook, [.short])
    }

    func testIrregularNeedsThreeCyclesAndMoreThanNineDays() {
        XCTAssertEqual(insights([26, 35]).worthALook, [])
        XCTAssertEqual(insights([26, 37]).worthALook, [])
        XCTAssertEqual(insights([26, 30, 35]).worthALook, [])
        XCTAssertEqual(insights([26, 30, 36]).worthALook, [.irregular])
    }

    func testBirthControlHoldsBackLengthAndLightButNotHeavy() {
        let tags = [Tag(cycle: 1, day: 20, raw: FlowInsights.birthControlTag)]
            + heavy(0, days: 1...2) + heavy(1, days: 1...2)
        let result = insights([39, 45, 26], tags: tags)
        XCTAssertTrue(result.rangesDoNotApply)
        XCTAssertEqual(result.worthALook, [.heavy])
        XCTAssertFalse(result.longSummary.localizedCaseInsensitiveContains("birth control"))
    }

    // MARK: Too little

    func testNotEnoughUntilThreeCyclesUnlessSomethingStandsOut() {
        XCTAssertFalse(insights([]).hasEnough)
        XCTAssertFalse(insights([28, 28]).hasEnough)
        XCTAssertTrue(insights([28, 28, 28]).hasEnough)
        XCTAssertTrue(insights([40, 40]).hasEnough)
        XCTAssertEqual(insights([]).summary, "Not enough to go on yet. Mark Light or Heavy when you log Flow.")
    }

    func testNothingSaysHowLongAPeriodLasted() {
        let samples = [insights([28, 28, 28]), insights([39, 45, 26]), insights([23, 23, 95])]
        for text in samples.flatMap({ [$0.summary, $0.longSummary] }) {
            XCTAssertFalse(text.localizedCaseInsensitiveContains("period lasted"))
            XCTAssertFalse(text.contains("5 days."))
        }
    }

    // MARK: In your cycles

    func testHistoryCountsSymptomsPerCycleAndDaysPerPhase() {
        let mood = TagFormLogic.headlineSymptoms(for: .luteal)[0]
        let fatigue = EnergyHistory.fatigue
        let made = data([28, 28, 28, 28], tags: [
            Tag(cycle: 0, day: 24, raw: mood.raw), Tag(cycle: 2, day: 25, raw: mood.raw), Tag(cycle: 3, day: 3, raw: mood.raw),
            Tag(cycle: 0, day: 24, raw: fatigue.raw), Tag(cycle: 0, day: 25, raw: fatigue.raw), Tag(cycle: 1, day: 2, raw: fatigue.raw),
            Tag(cycle: 4, day: 1, raw: fatigue.raw),
        ])
        let history = CycleHistory.make(events: made.events, archivedBlocks: made.blocks)
        XCTAssertEqual(history.hits(for: mood, in: .luteal), [true, false, true, false])
        XCTAssertEqual(CycleHistory.hitsText(history.hits(for: mood, in: .luteal)), "2 of your last 4 cycles")
        XCTAssertEqual(history.dayCount(for: fatigue, in: .luteal), 2)
        XCTAssertEqual(history.dayCount(for: fatigue, in: .menstrual), 1, "the running cycle does not count")
        XCTAssertEqual(CycleHistory.make(events: [], archivedBlocks: []).cyclesNeeded, 3)
    }

    func testHistoryCountsTheSameFeelingUnderEveryTagName() {
        let made = data([28, 28, 28], tags: [
            Tag(cycle: 0, day: 24, raw: "Mood:Tired"), Tag(cycle: 1, day: 24, raw: "Mood:Low Energy"),
            Tag(cycle: 2, day: 24, raw: "Mood:Energetic"), Tag(cycle: 0, day: 25, raw: "Dietary:Chocolate Craving"),
            Tag(cycle: 1, day: 25, raw: "Dietary:Increased Thirst"), Tag(cycle: 0, day: 2, raw: "Other:Water Retention"),
            Tag(cycle: 1, day: 2, raw: "Symptom:Mild Cramping"), Tag(cycle: 2, day: 9, raw: "Intimacy:High Libido"),
        ])
        let history = CycleHistory.make(events: made.events, archivedBlocks: made.blocks)
        func hits(_ value: String, _ phase: Event.EventType) -> [Bool] { history.hits(for: TagPick(category: .symptom, value: value), in: phase) }
        XCTAssertEqual(history.dayCount(for: EnergyHistory.fatigue, in: .luteal), 2)
        XCTAssertEqual(history.dayCount(for: EnergyHistory.increased, in: .luteal), 1)
        XCTAssertEqual(hits("Food Cravings", .luteal), [true, false, false], "thirst is not a craving")
        XCTAssertEqual(hits("Bloating", .menstrual), [true, false, false])
        XCTAssertEqual(hits("Cramps", .menstrual), [false, true, false])
        XCTAssertEqual(hits("Higher Libido", .follicular), [false, false, true])
        XCTAssertEqual(EnergyHistory.counts(history: history, phase: .luteal).line,
                       "You logged low energy on 2 days and high energy on 1 day in this phase, over your last 3 cycles.")
        XCTAssertEqual(EnergyHistory.counts(history: history, phase: .follicular).line,
                       "No energy tags logged in this phase over your last 3 cycles.")
    }
}
