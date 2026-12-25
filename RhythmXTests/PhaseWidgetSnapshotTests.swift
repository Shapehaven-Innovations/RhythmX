import XCTest
@testable import RhythmX

final class PhaseWidgetSnapshotTests: XCTestCase {
    private let anchor = Calendar.current.date(from: DateComponents(year: 2024, month: 1, day: 1))!
    private func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: anchor)! }

    func testActiveCycle() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(13))
        XCTAssertEqual(s.cycleDay, 14)
        XCTAssertEqual(s.phase, events.first { $0.date.startOfDay == day(13).startOfDay }?.eventType)
        XCTAssertEqual(s.daysUntilNext, 15)
        XCTAssertTrue(s.isActive)
    }

    func testNoDataIsEmpty() {
        let s = PhaseWidgetSnapshot.make(events: [], archived: [], today: anchor)
        XCTAssertEqual(s, PhaseWidgetSnapshot(phase: nil, cycleDay: nil, daysUntilNext: nil))
        XCTAssertFalse(s.isActive)
    }

    func testGapDayKeepsDayButNoPhase() {
        var events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        events.removeAll { $0.date.startOfDay == day(13).startOfDay }
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(13))
        XCTAssertEqual(s.cycleDay, 14)
        XCTAssertNil(s.phase)
    }

    func testOverdueHidesCountdown() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(40))
        XCTAssertNil(s.daysUntilNext)
        XCTAssertEqual(s.overdueDays, 12)   // next = day(28)
        XCTAssertTrue(s.isActive, "a late period keeps the cycle active, in the luteal phase")
        XCTAssertEqual(s.phase, .luteal)
    }

    func testLateDayIsActiveLutealAndLate() {
        var events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        events.append(Event(eventType: .luteal, date: day(29), note: Event.lateDayNote, tags: "Symptom:Cramps", mode: .cycle))
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(30))
        XCTAssertTrue(s.isActive)
        XCTAssertEqual(s.cycleDay, 31)
        XCTAssertEqual(s.phase, .luteal)
        XCTAssertEqual(s.overdueDays, 2)
        XCTAssertNil(s.daysUntilNext)
        XCTAssertNil(s.nextPeriodDate)
        XCTAssertNil(s.nextPhase)
        XCTAssertNil(s.daysUntilNextPhase)
        XCTAssertEqual(s.cycleLength, 28, "the expected length, not stretched by late days")
        XCTAssertEqual(s.cycleStartDate, anchor.startOfDay)
    }

    func testLateDayBeyondCapIsInactive() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(28 + Event.maxLateDays))
        XCTAssertFalse(s.isActive)
        XCTAssertNil(s.phase)
        XCTAssertNil(s.cycleStartDate)
        XCTAssertEqual(s.overdueDays, Event.maxLateDays)
    }

    func testExpectedDayIsLutealPeriodToday() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(28))
        XCTAssertEqual(s.cycleDay, 29)
        XCTAssertEqual(s.phase, .luteal)
        XCTAssertEqual(s.daysUntilNext, 0)
        XCTAssertEqual(s.nextPhase, .menstrual)
        XCTAssertEqual(s.daysUntilNextPhase, 0)
    }

    func testLateHeroSaysPeriodIsLate() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(30))
        let hero = TodayHero.make(mode: .cycle, snapshot: s, today: day(30))
        XCTAssertEqual(hero.eyebrow, "Luteal · Day 31")
        XCTAssertEqual(hero.headline, "2 days late")
    }

    func testMenstrualHeroShowsPeriodDayNotCountdown() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 32)
        for offset in [0, 2] {
            let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(offset))
            XCTAssertEqual(s.phase, .menstrual)
            let hero = TodayHero.make(mode: .cycle, snapshot: s, today: day(offset))
            XCTAssertEqual(hero.eyebrow, "Menstrual")
            XCTAssertEqual(hero.lead, "Period")
            XCTAssertEqual(hero.headline, "Day \(offset + 1)")
            XCTAssertEqual(hero.detail, "Next expected \(TodayHero.shortDate(day(32)))")
        }
    }

    func testHeroCountsDownAgainAfterThePeriod() throws {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 32)
        let offset = try XCTUnwrap((0..<32).first { d in
            PhaseWidgetSnapshot.make(events: events, archived: [], today: day(d)).phase == .follicular
        })
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(offset))
        let hero = TodayHero.make(mode: .cycle, snapshot: s, today: day(offset))
        XCTAssertEqual(hero.lead, "Period in")
        XCTAssertEqual(hero.headline, "\(32 - offset) days")
    }

    func testNotOverdueHasNoOverdueDays() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        XCTAssertNil(PhaseWidgetSnapshot.make(events: events, archived: [], today: day(13)).overdueDays)
        XCTAssertNil(PhaseWidgetSnapshot.make(events: [], archived: [], today: anchor).overdueDays)
    }

    func testDueTodayStaysActiveLutealWithZeroDays() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(28))
        XCTAssertEqual(s.daysUntilNext, 0)
        XCTAssertTrue(s.isActive, "the day after the generated cycle is a late luteal day")
    }

    func testLoadFromDefaultsAndCorruptData() {
        let suite = "test.snapshot"
        UserDefaults(suiteName: suite)!.removePersistentDomain(forName: suite)
        let d = UserDefaults(suiteName: suite)!
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        d.set(try! JSONEncoder().encode(events), forKey: PersistenceKeys.events)
        XCTAssertEqual(PhaseWidgetSnapshot.load(defaults: d, today: day(13)).cycleDay, 14)

        d.set(Data("not json".utf8), forKey: PersistenceKeys.events)
        XCTAssertFalse(PhaseWidgetSnapshot.load(defaults: d, today: day(13)).isActive)
    }

    func testTimelineHasOneEntryPerDayAndAdvances() {
        let suite = "test.timeline"
        UserDefaults(suiteName: suite)!.removePersistentDomain(forName: suite)
        let d = UserDefaults(suiteName: suite)!
        d.set(try! JSONEncoder().encode(CycleGenerator.events(startDate: anchor, cycleLength: 28)), forKey: PersistenceKeys.events)

        let entries = PhaseWidgetSnapshot.timeline(defaults: d, from: day(13), days: 3)

        XCTAssertEqual(entries.map(\.snapshot.cycleDay), [14, 15, 16])
        XCTAssertEqual(entries[0].date, day(13))
        XCTAssertEqual(entries[1].date, day(14).startOfDay)
        XCTAssertEqual(entries[2].date, day(15).startOfDay)
    }

    // MARK: - Next phase / cycle length

    func testNextPhaseMidCycle() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let today = day(13)
        let cur = events.first { $0.date.startOfDay == today.startOfDay }!.eventType
        let expected = events.filter { $0.date.startOfDay > today.startOfDay && $0.eventType != cur }
            .min { $0.date < $1.date }!
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: today)
        XCTAssertEqual(s.nextPhase, expected.eventType)
        XCTAssertEqual(s.daysUntilNextPhase,
                       Calendar.current.dateComponents([.day], from: today.startOfDay, to: expected.date.startOfDay).day)
        XCTAssertEqual(s.cycleLength, 28)
        XCTAssertEqual(s.nextPeriodDate, day(28))
    }

    func testLastPhaseRollsIntoMenstrualAtPeriodDate() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(20))
        XCTAssertEqual(s.phase, .luteal)
        XCTAssertEqual(s.nextPhase, .menstrual)
        XCTAssertEqual(s.daysUntilNextPhase, 8)
        XCTAssertEqual(s.daysUntilNextPhase, s.daysUntilNext)
    }

    func testLastDayOfCycleNextPhaseIsTomorrow() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(27))
        XCTAssertEqual(s.nextPhase, .menstrual)
        XCTAssertEqual(s.daysUntilNextPhase, 1)
    }

    func testNoNextPhaseWithoutCycleDayOrWhenInactive() {
        let empty = PhaseWidgetSnapshot.make(events: [], archived: [], today: anchor)
        XCTAssertNil(empty.nextPhase); XCTAssertNil(empty.daysUntilNextPhase); XCTAssertNil(empty.cycleLength)

        var events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        events.removeAll { $0.date.startOfDay == day(13).startOfDay }   // gap day: no current phase
        let gap = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(13))
        XCTAssertNil(gap.nextPhase)

        let overdue = PhaseWidgetSnapshot.make(events: CycleGenerator.events(startDate: anchor, cycleLength: 28), archived: [], today: day(40))
        XCTAssertNil(overdue.nextPhase); XCTAssertEqual(overdue.cycleLength, 28, "late: the expected length")
        let beyond = PhaseWidgetSnapshot.make(events: CycleGenerator.events(startDate: anchor, cycleLength: 28), archived: [],
                                              today: day(28 + Event.maxLateDays))
        XCTAssertNil(beyond.nextPhase); XCTAssertNil(beyond.cycleLength)
    }

    func testPeriodSoonThreshold() {
        XCTAssertTrue(PhaseWidgetSnapshot(phase: .luteal, cycleDay: 25, daysUntilNext: 3).isPeriodSoon)
        XCTAssertTrue(PhaseWidgetSnapshot(phase: .luteal, cycleDay: 27, daysUntilNext: 1).isPeriodSoon)
        XCTAssertFalse(PhaseWidgetSnapshot(phase: .luteal, cycleDay: 24, daysUntilNext: 4).isPeriodSoon)
        XCTAssertFalse(PhaseWidgetSnapshot(phase: nil, cycleDay: nil, daysUntilNext: nil).isPeriodSoon)
    }

    // MARK: - Fertile window

    private var cycleEvents: [Event] { CycleGenerator.events(startDate: anchor, cycleLength: 28) }

    func testInsideFertileWindow() {
        let s = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [], today: day(9))
        XCTAssertTrue(s.isFertileToday)
        XCTAssertEqual(s.fertileEndsIn, 7)       // window runs through day(16)
        XCTAssertNil(s.fertileStartsIn)
    }

    func testLastFertileDayEndsToday() {
        let s = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [], today: day(16))
        XCTAssertTrue(s.isFertileToday)
        XCTAssertEqual(s.fertileEndsIn, 0)
    }

    func testBeforeWindowCountsDown() {
        let s = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [], today: day(5))
        XCTAssertFalse(s.isFertileToday)
        XCTAssertEqual(s.fertileStartsIn, 4)
        XCTAssertNil(s.fertileEndsIn)
    }

    func testAfterWindowHasNothingUpcoming() {
        let s = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [], today: day(17))
        XCTAssertFalse(s.isFertileToday)
        XCTAssertNil(s.fertileStartsIn)
        XCTAssertNil(s.fertileEndsIn)
    }

    func testManualOverridesChangeSnapshot() {
        var o = FertileOverrides()
        o.removed = [FertileWindow.dayKey(day(9))]
        o.added = [FertileWindow.dayKey(day(20))]
        let early = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [], today: day(8), fertileOverrides: o)
        XCTAssertEqual(early.fertileStartsIn, 2)                     // day 9 removed, window now starts day 10
        let late = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [], today: day(17), fertileOverrides: o)
        XCTAssertEqual(late.fertileStartsIn, 3)                      // manual day(20)
    }

    func testNoDataHasNoFertileInfo() {
        let s = PhaseWidgetSnapshot.make(events: [], archived: [], today: anchor)
        XCTAssertFalse(s.isFertileToday)
        XCTAssertNil(s.fertileStartsIn); XCTAssertNil(s.fertileEndsIn)
    }

    // MARK: - Cycle start and averages

    func testCycleStartAndAveragesFromCurrentCycle() {
        let s = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [], today: day(13))
        XCTAssertEqual(s.cycleStartDate, anchor)
        XCTAssertEqual(s.averageCycleLength, 28)
        XCTAssertEqual(s.averagePeriodLength, 5)
    }

    func testAveragesPreferArchivedCycles() {
        let start = Calendar.current.date(byAdding: .day, value: -30, to: anchor)!
        let archivedEvents = CycleGenerator.events(startDate: start, cycleLength: 30)
        let grouped = Dictionary(grouping: archivedEvents, by: { $0.eventType })
            .map { ArchivedDataBlock.PhaseEvents(eventType: $0.key, events: $0.value) }
        let block = ArchivedDataBlock(date: start, groupedEvents: grouped)
        let s = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [block], today: day(13))
        XCTAssertEqual(s.averageCycleLength, 30)
        XCTAssertEqual(s.cycleStartDate, anchor)
    }

    func testNoCycleStartWhenInactive() {
        let overdue = PhaseWidgetSnapshot.make(events: cycleEvents, archived: [], today: day(28 + Event.maxLateDays))
        XCTAssertNil(overdue.cycleStartDate, "beyond the late-day cap")
        let empty = PhaseWidgetSnapshot.make(events: [], archived: [], today: anchor)
        XCTAssertNil(empty.cycleStartDate)
        XCTAssertNil(empty.averageCycleLength)
        XCTAssertNil(empty.averagePeriodLength)
    }

    // MARK: - Late period review fixes

    func testNextPhaseCopySaysTodayOnExpectedDay() {
        let events = CycleGenerator.events(startDate: anchor, cycleLength: 28)
        let s = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(28))
        XCTAssertEqual(s.nextPhaseCountdown, "Today", "never \"In 0 days\"")
        XCTAssertEqual(s.nextPhaseSpoken, "Menstrual Phase starts today")
        let mid = PhaseWidgetSnapshot.make(events: events, archived: [], today: day(13))
        XCTAssertEqual(mid.nextPhaseCountdown, mid.daysUntilNextPhase.map { "In \($0) day\($0 == 1 ? "" : "s")" })
        XCTAssertEqual(PhaseWidgetSnapshot(phase: .luteal, cycleDay: 20, daysUntilNext: 9, nextPhase: .menstrual,
                                           daysUntilNextPhase: 1).nextPhaseSpoken, "Menstrual Phase starts in 1 day")
        XCTAssertNil(PhaseWidgetSnapshot(phase: nil, cycleDay: nil, daysUntilNext: nil).nextPhaseCountdown)
    }

    func testHeroMarkerParksAtEndOfLutealArcOnLateDay() {
        XCTAssertEqual(TodayHeroView.markerFraction(day: 14, cycleLength: 28), 13.5 / 28, accuracy: 1e-9)
        XCTAssertEqual(TodayHeroView.markerFraction(day: 28, cycleLength: 28), 27.5 / 28, accuracy: 1e-9)
        XCTAssertEqual(TodayHeroView.markerFraction(day: 31, cycleLength: 28), 27.5 / 28, accuracy: 1e-9,
                       "a late day must not wrap into the menstrual arc")
    }

    func testSettingsCycleTitleShowsLateDays() {
        XCTAssertEqual(SettingsCycleInfoView.cycleTitle(day: 14, length: 28, nextPeriod: day(28), today: day(13)),
                       "Day 14 of 28")
        XCTAssertEqual(SettingsCycleInfoView.cycleTitle(day: 29, length: 28, nextPeriod: day(28), today: day(28)),
                       "Day 29 · due today")
        XCTAssertEqual(SettingsCycleInfoView.cycleTitle(day: 30, length: 28, nextPeriod: day(31), today: day(29)),
                       "Day 30", "a longer-than-average cycle that is not late never reads \"of 28\"")
        XCTAssertEqual(SettingsCycleInfoView.cycleTitle(day: 30, length: 28, nextPeriod: day(28), today: day(29)),
                       "Day 30 · 1 day late")
        XCTAssertEqual(SettingsCycleInfoView.cycleTitle(day: 31, length: 28, nextPeriod: day(28), today: day(30)),
                       "Day 31 · 2 days late")
        XCTAssertEqual(SettingsCycleInfoView.cycleTitle(day: nil, length: 28, nextPeriod: nil, today: day(0)),
                       "No active cycle")
    }
}
