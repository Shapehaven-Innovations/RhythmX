import XCTest
@testable import RhythmX

/// An ovulation test moves the running cycle's estimate, and taking it back restores the earlier one. Day numbers in
/// the comments count from 1; offsets from 0.
@MainActor
final class RunningCycleEstimateTests: XCTestCase {
    private let calendar = Calendar.current
    private let start = Calendar.current.date(from: DateComponents(year: 2024, month: 6, day: 1))!
    private let positive = "Planning:Ovulation Test Positive"
    private let peak = "Planning:Ovulation Test Peak"
    private var savedEvents: Data?
    private var savedEstimate: Data?

    override func setUp() {
        savedEvents = AppGroup.defaults.data(forKey: PersistenceKeys.events)
        savedEstimate = AppGroup.defaults.data(forKey: PersistenceKeys.runningCycleEstimate)
        AppGroup.defaults.removeObject(forKey: PersistenceKeys.events)
        AppGroup.defaults.removeObject(forKey: PersistenceKeys.runningCycleEstimate)
    }

    override func tearDown() {
        AppGroup.defaults.set(savedEvents, forKey: PersistenceKeys.events)
        AppGroup.defaults.set(savedEstimate, forKey: PersistenceKeys.runningCycleEstimate)
    }

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: start)! }
    private func offset(_ event: Event) -> Int { calendar.dateComponents([.day], from: start, to: event.date.startOfDay).day! }

    private func cycle(_ tags: [Int: String] = [:]) -> [Event] {
        CycleGenerator.events(startDate: start, cycleLength: 28).map { event in
            var event = event
            event.tags = tags[offset(event)] ?? ""
            return event
        }
    }

    private func estimate(chosen: Bool = false, length: Int = 28) -> RunningCycleEstimate {
        RunningCycleEstimate(start: start, length: length, isChosen: chosen)
    }

    private func ovulation(_ events: [Event]) -> [Int] { events.filter { $0.eventType == .ovulation }.map(offset).sorted() }
    private func length(_ events: [Event]) -> Int { Event.generatedCycleEvents(events).map(offset).max()! + 1 }
    private func layout(_ events: [Event]) -> [String] {
        events.sorted { $0.date < $1.date }.map { "\(offset($0)) \($0.eventType) \($0.note) \($0.tags)" }
    }

    // MARK: - apply

    func testAPositiveTestMovesOvulationAndTheNextPeriod() {
        let before = cycle([17: positive, 3: "Symptom:Cramps", 25: "Mood:Calm"])
        let after = RunningCycleEstimate.apply(events: before, estimate: estimate())
        XCTAssertEqual(ovulation(after), [17, 18, 19], "ovulation on day 19, one day on each side")
        XCTAssertEqual(length(after), 31, "the next period 13 days after day 19")
        XCTAssertEqual(CyclePredictionService.nextPeriodStart(events: after, archivedBlocks: []), day(31))
        XCTAssertEqual(after.filter { !$0.tags.isEmpty }.map(\.id), before.filter { !$0.tags.isEmpty }.map(\.id))
        XCTAssertTrue(after.filter { offset($0) >= 28 }.allSatisfy { $0.tags.isEmpty && $0.eventType == .luteal })
        XCTAssertEqual(layout(RunningCycleEstimate.apply(events: after, estimate: estimate())), layout(after), "doing it again changes nothing")
    }

    func testAChosenLengthStays() {
        let after = RunningCycleEstimate.apply(events: cycle([17: positive]), estimate: estimate(chosen: true))
        XCTAssertEqual(ovulation(after), [17, 18, 19])
        XCTAssertEqual(length(after), 28)
    }

    func testAChosenLengthIgnoresATestPastItsEnd() {
        let before = cycle([27: positive])
        XCTAssertEqual(layout(RunningCycleEstimate.apply(events: before, estimate: estimate(chosen: true))), layout(before))
    }

    func testWithoutTheTestTheFirstLayoutComesBack() {
        for testDay in [7, 17, 24] {
            let original = cycle([26: "Mood:Calm"])
            var events = original
            events[testDay].tags = positive
            var moved = RunningCycleEstimate.apply(events: events, estimate: estimate())
            XCTAssertNotEqual(ovulation(moved), ovulation(original))
            let index = moved.firstIndex { offset($0) == testDay }!
            moved[index].tags = "Planning:Ovulation Test Negative"
            events[testDay].tags = "Planning:Ovulation Test Negative"
            XCTAssertEqual(layout(RunningCycleEstimate.apply(events: moved, estimate: estimate())), layout(events), "test on offset \(testDay)")
        }
    }

    func testPeakWinsAndTheLatestCounts() {
        XCTAssertEqual(ovulation(RunningCycleEstimate.apply(events: cycle([12: peak, 17: positive]), estimate: estimate())), [12, 13, 14])
        XCTAssertEqual(ovulation(RunningCycleEstimate.apply(events: cycle([12: positive, 17: positive]), estimate: estimate())), [17, 18, 19])
    }

    func testATestDuringThePeriodIsIgnored() {
        let before = cycle([3: positive])
        XCTAssertEqual(layout(RunningCycleEstimate.apply(events: before, estimate: estimate())), layout(before))
    }

    func testAnEstimateOfAnotherCycleIsIgnored() {
        let before = cycle([17: positive])
        let other = RunningCycleEstimate(start: day(-28), length: 28, isChosen: false)
        XCTAssertEqual(layout(RunningCycleEstimate.apply(events: before, estimate: other)), layout(before))
    }

    func testAnEarlyTestShortensTheCycleAndKeepsTaggedDays() throws {
        let after = RunningCycleEstimate.apply(events: cycle([7: positive, 25: "Mood:Calm"]), estimate: estimate())
        XCTAssertEqual(length(after), 21)
        let late = try XCTUnwrap(after.first { offset($0) == 25 })
        XCTAssertTrue(late.isLateCarrier)
        XCTAssertEqual(late.tags, "Mood:Calm")
        XCTAssertFalse(after.contains { offset($0) == 24 }, "an untagged day past the end goes")
    }

    func testATestOnALateDayMakesTheCycleLonger() {
        let late = Event(eventType: .luteal, date: day(30), note: Event.lateDayNote, tags: positive)
        let after = RunningCycleEstimate.apply(events: cycle() + [late], estimate: estimate())
        XCTAssertEqual(ovulation(after), [30, 31, 32])
        XCTAssertEqual(length(after), 44)
        XCTAssertEqual(Set(after.map(offset)).count, after.count, "one event a day")
    }

    func testMenopauseEntriesAreNeverTouched() {
        let entry = Event(eventType: .follicular, date: day(17), note: "", tags: positive, mode: .menopause)
        let after = RunningCycleEstimate.apply(events: cycle() + [entry], estimate: estimate())
        XCTAssertEqual(layout(after), layout(cycle() + [entry]))
    }

    // MARK: - Store

    func testLoggingAndClearingATestInTheStore() {
        let store = EventStore(preview: true)
        store.replaceAll(cycle())
        XCTAssertTrue(store.logTag(positive, on: day(17), mode: .planning))
        XCTAssertEqual(ovulation(store.events), [17, 18, 19])
        XCTAssertEqual(length(store.events), 31)
        XCTAssertEqual(RunningCycleEstimate.load()?.length, 28, "the estimate before the test is kept")
        XCTAssertTrue(store.logTag("Mood:Calm", on: day(20), mode: .cycle))
        XCTAssertEqual(length(store.events), 31, "another tag moves nothing")
        XCTAssertTrue(store.clearTag(positive, on: day(17)))
        XCTAssertEqual(length(store.events), 28)
        XCTAssertEqual(ovulation(store.events), ovulation(cycle()))
    }

    func testTheMovedLayoutSurvivesALaunch() {
        let store = EventStore(preview: true)
        store.replaceAll(cycle())
        store.logTag(positive, on: day(17), mode: .planning)
        let relaunched = EventStore()
        XCTAssertEqual(ovulation(relaunched.events), [17, 18, 19])
        XCTAssertEqual(length(relaunched.events), 31)
        relaunched.clearTag(positive, on: day(17))
        XCTAssertEqual(length(relaunched.events), 28)
    }

    func testDeletingTheTestDayRestoresTheEstimate() throws {
        let store = EventStore(preview: true)
        store.replaceAll(cycle())
        store.logTag(positive, on: day(17), mode: .planning)
        store.delete(try XCTUnwrap(store.events.first { offset($0) == 17 }))
        XCTAssertEqual(length(store.events), 28)
    }

    func testDeletingTheLastDayIsNotUndone() throws {
        let store = EventStore(preview: true)
        store.replaceAll(cycle(), estimate: estimate())
        store.delete(try XCTUnwrap(store.events.first { offset($0) == 27 }))
        store.rephaseRunningCycle()
        XCTAssertEqual(length(store.events), 27)
    }

    /// Moving a late test one day on in the phase tag editor: clearing the old day must not take the new one with it.
    func testEditingSeveralDaysAtOnceKeepsEveryTag() throws {
        let store = EventStore(preview: true)
        store.replaceAll(cycle(), estimate: estimate())
        store.add(Event(id: "late", eventType: .luteal, date: day(29), note: Event.lateDayNote))
        store.logTag(positive, on: day(29), mode: .planning)
        let from = try XCTUnwrap(store.events.first { offset($0) == 29 }), to = try XCTUnwrap(store.events.first { offset($0) == 30 })
        store.setTags([from.id: "", to.id: positive])
        XCTAssertEqual(store.events.filter { !$0.tags.isEmpty }.map(offset), [30])
        XCTAssertEqual(ovulation(store.events), [30, 31, 32])

        store.replaceAll(cycle(), estimate: estimate())
        store.logTag(positive, on: day(17), mode: .planning)
        let test = try XCTUnwrap(store.events.first { offset($0) == 17 }), next = try XCTUnwrap(store.events.first { offset($0) == 18 })
        store.setTags([test.id: "", next.id: "Mood:Calm"])
        XCTAssertEqual(ovulation(store.events), ovulation(cycle()), "no day keeps the phase the test gave it")
        XCTAssertEqual(store.events.first { offset($0) == 18 }?.tags, "Mood:Calm")
    }

    func testDeletingTheLastDayOfATestedCycleKeepsTheEarlierEstimate() throws {
        let store = EventStore(preview: true)
        store.replaceAll(cycle(), estimate: estimate())
        store.logTag(positive, on: day(17), mode: .planning)
        store.delete(try XCTUnwrap(store.events.first { offset($0) == 30 }))
        XCTAssertEqual(store.currentEstimate?.length, 28)
        store.clearTag(positive, on: day(17))
        XCTAssertEqual(length(store.events), 28)
    }

    func testDeletingTheFirstDayKeepsHerLength() throws {
        let store = EventStore(preview: true)
        store.replaceAll(cycle(), estimate: estimate(chosen: true))
        store.delete(try XCTUnwrap(store.events.first { offset($0) == 0 }))
        XCTAssertEqual(store.chosenLength, 27, "the cycle starts a day later and ends on the same day")
        store.logTag(positive, on: day(17), mode: .planning)
        XCTAssertEqual(length(store.events), 28, "counted from the old first day: the next period stays")
        XCTAssertEqual(ovulation(store.events), [17, 18, 19])
    }

    /// Onboarding and earlier versions store no estimate. The widget can log a test while the app is closed.
    func testAWidgetTestAfterALaunchMovesTheNextPeriod() throws {
        EventStore(preview: true).replaceAll(cycle())
        _ = EventStore()
        var onDisk = cycle([17: positive])
        onDisk[17].id = "test"
        AppGroup.defaults.set(try JSONEncoder().encode(onDisk), forKey: PersistenceKeys.events)
        let relaunched = EventStore()
        XCTAssertEqual(ovulation(relaunched.events), [17, 18, 19])
        XCTAssertEqual(length(relaunched.events), 31)
    }

    func testAFreshStretchKeepsThePickedLength() {
        let store = EventStore(preview: true)
        store.generateCycleEvents(startDate: start, cycleLength: 33)
        XCTAssertEqual(store.chosenLength, 33)
    }

    func testChosenLengthInTheStore() {
        let store = EventStore(preview: true)
        store.replaceAll(cycle([17: positive]), estimate: estimate(chosen: true))
        XCTAssertEqual(ovulation(store.events), [17, 18, 19], "a kept test counts as soon as the period is logged")
        XCTAssertEqual(length(store.events), 28)
        XCTAssertEqual(store.chosenLength, 28)
        store.replaceAll(cycle(), estimate: estimate())
        XCTAssertNil(store.chosenLength)
    }

    /// A cycle that already held a positive test when the app was updated: its earlier estimate is unknown.
    func testATestFromBeforeTheUpdateMovesOnlyTheWindow() {
        let store = EventStore(preview: true)
        store.replaceAll(cycle([17: positive]))
        store.rephaseRunningCycle()
        store.rephaseRunningCycle()
        XCTAssertEqual(ovulation(store.events), [17, 18, 19])
        XCTAssertEqual(length(store.events), 28)
    }

    // MARK: - Log Period

    func testWhatLogPeriodStores() {
        XCTAssertEqual(RunningCycleEstimate.logged(start: start, shownLength: 29, usedStepper: false, editing: nil),
                       RunningCycleEstimate(start: start, length: 29, isChosen: false))
        XCTAssertEqual(RunningCycleEstimate.logged(start: start, shownLength: 33, usedStepper: true, editing: nil),
                       RunningCycleEstimate(start: start, length: 33, isChosen: true))
        // The sheet shows 31 because of a test; only the first day was changed.
        XCTAssertEqual(RunningCycleEstimate.logged(start: day(1), shownLength: 31, usedStepper: false, editing: estimate()),
                       RunningCycleEstimate(start: day(1), length: 28, isChosen: false))
        XCTAssertTrue(RunningCycleEstimate.logged(start: day(1), shownLength: 28, usedStepper: false, editing: estimate(chosen: true)).isChosen)
    }

    // MARK: - Backup

    func testBackupCarriesTheEstimate() throws {
        let store = EventStore(preview: true), archive = ArchivedDataStore(), settings = AppSettings()
        store.replaceAll(cycle(), estimate: estimate())
        store.logTag(positive, on: day(17), mode: .planning)
        let file = try BackupFile.make(BackupService.makePayload(events: store, archived: archive, settings: settings, notes: NoteStore(defaults: UserDefaults(suiteName: "RunningCycleEstimateTests-notes")!)), appVersion: "2.4", passphrase: nil)
        let payload = try BackupFile.open(file, passphrase: nil)
        for mode in [RestoreMode.replace, .merge] {
            store.clearAllEvents()
            XCTAssertNil(RunningCycleEstimate.load())
            BackupService.restore(payload, mode: mode, events: store, archived: archive, settings: settings, notes: NoteStore(defaults: UserDefaults(suiteName: "RunningCycleEstimateTests-notes")!))
            XCTAssertEqual(length(store.events), 31, "\(mode)")
            store.clearTag(positive, on: day(17))
            XCTAssertEqual(length(store.events), 28, "\(mode)")
        }
    }

    /// A new phone: the period was logged again in onboarding (28 days, not chosen), then the backup is merged in.
    func testMergeOntoOnboardingDataKeepsTheFilesLength() {
        let store = EventStore(preview: true), archive = ArchivedDataStore(), settings = AppSettings()
        let long = CycleGenerator.events(startDate: start, cycleLength: 33)
        func merge(_ estimate: RunningCycleEstimate?, onto phone: RunningCycleEstimate) -> Int {
            store.replaceAll(CycleGenerator.events(startDate: start, cycleLength: phone.length), estimate: phone)
            BackupService.restore(BackupPayload(events: long, archivedBlocks: [], settings: settings.settingsSnapshot(), runningCycleEstimate: estimate),
                                  mode: .merge, events: store, archived: archive, settings: settings, notes: NoteStore(defaults: UserDefaults(suiteName: "RunningCycleEstimateTests-notes")!))
            return length(store.events)
        }
        XCTAssertEqual(merge(estimate(chosen: true, length: 33), onto: estimate()), 33)
        XCTAssertEqual(store.chosenLength, 33)
        XCTAssertEqual(merge(nil, onto: estimate()), 33, "an older file without the field")
        store.replaceAll(cycle(), estimate: estimate())
        store.logTag(positive, on: day(17), mode: .planning)
        BackupService.restore(BackupPayload(events: cycle(), archivedBlocks: [], settings: settings.settingsSnapshot()),
                              mode: .merge, events: store, archived: archive, settings: settings, notes: NoteStore(defaults: UserDefaults(suiteName: "RunningCycleEstimateTests-notes")!))
        store.clearTag(positive, on: day(17))
        XCTAssertEqual(length(store.events), 28, "an older file never replaces the estimate from before a test")
        XCTAssertEqual(merge(estimate(length: 33), onto: estimate(chosen: true, length: 30)), 30, "a length chosen on the phone wins")
        XCTAssertEqual(store.chosenLength, 30)
    }

    func testABackupWithoutTheFieldStillOpens() throws {
        let payload = BackupPayload(events: cycle(), archivedBlocks: [], settings: AppSettings().settingsSnapshot())
        XCTAssertFalse((String(bytes: try JSONEncoder().encode(payload), encoding: .utf8) ?? "").contains("runningCycleEstimate"), "left out when nil")
        let opened = try BackupFile.open(BackupFile.make(payload, appVersion: "2.3", passphrase: nil), passphrase: nil)
        XCTAssertNil(opened.runningCycleEstimate)
        XCTAssertEqual(opened.events.count, 28)
    }

    // MARK: - When there is no window

    private func block(_ from: Int, _ length: Int) -> ArchivedDataBlock {
        let events = CycleGenerator.events(startDate: day(from), cycleLength: length)
        return ArchivedDataBlock(date: day(from), groupedEvents: Dictionary(grouping: events, by: \.eventType).map { .init(eventType: $0.key, events: $0.value) })
    }

    func testWhenTheRunningWindowIsHidden() {
        let varied = [block(-87, 24), block(-63, 28), block(-35, 35)]
        XCTAssertTrue(CycleForecast.hidesRunningWindow(events: cycle(), archivedBlocks: varied))
        let tested = RunningCycleEstimate.apply(events: cycle([17: positive]), estimate: estimate(chosen: true))
        XCTAssertFalse(CycleForecast.hidesRunningWindow(events: tested, archivedBlocks: varied), "a test placed it")
        let tooLate = RunningCycleEstimate.apply(events: cycle([27: positive]), estimate: estimate(chosen: true))
        XCTAssertTrue(CycleForecast.hidesRunningWindow(events: tooLate, archivedBlocks: varied), "this test placed nothing")
        XCTAssertFalse(CycleForecast.hidesRunningWindow(events: cycle(), archivedBlocks: []))
        XCTAssertTrue(CycleForecast.hidesRunningWindow(events: CycleGenerator.events(startDate: start, cycleLength: 44), archivedBlocks: []))
        XCTAssertTrue(CycleForecast.hidesRunningWindow(events: CycleGenerator.events(startDate: start, cycleLength: 20), archivedBlocks: []))
        XCTAssertFalse(CycleForecast.hidesRunningWindow(events: [], archivedBlocks: varied))
    }

    func testAHiddenWindowIsHiddenEverywhereButHerOwnDaysStay() {
        var overrides = FertileOverrides()
        overrides.hidesEstimate = true
        XCTAssertTrue(FertileWindow.days(events: cycle(), overrides: overrides).isEmpty)
        let hidden = PlanningInsights.make(events: cycle(), overrides: overrides, today: day(10))
        XCTAssertNil(hidden.fertileWindow)
        XCTAssertNil(hidden.likelyOvulation)
        XCTAssertTrue(hidden.isHardToEstimate)
        XCTAssertTrue(hidden.hasCycle)
        XCTAssertNil(NotificationScheduler.fertileDates(events: cycle(), overrides: overrides, today: day(3)).ovulation)
        overrides.added = [FertileWindow.dayKey(day(12))]
        XCTAssertEqual(FertileWindow.days(events: cycle(), overrides: overrides), overrides.added)
        XCTAssertFalse(PlanningInsights.make(events: cycle(), overrides: overrides, today: day(10)).isHardToEstimate)
    }

    func testTheFertileStoreFollowsTheCycles() {
        let defaults = UserDefaults(suiteName: "RunningCycleEstimateTests")!
        defer { defaults.removePersistentDomain(forName: "RunningCycleEstimateTests") }
        let store = FertileStore(defaults: defaults)
        store.refresh(events: CycleGenerator.events(startDate: start, cycleLength: 44), archivedBlocks: [])
        XCTAssertTrue(store.days(events: cycle()).isEmpty)
        store.toggle(day(10), events: cycle())
        XCTAssertEqual(store.days(events: cycle()), [FertileWindow.dayKey(day(10))], "the switch adds a day although the estimate is hidden")
        XCTAssertEqual(FertileWindow.loadOverrides(from: defaults).hidesEstimate, true, "the widget reads it")
        store.refresh(events: cycle(), archivedBlocks: [])
        XCTAssertNil(store.overrides.hidesEstimate)
    }
}
