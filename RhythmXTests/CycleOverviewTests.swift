import SwiftUI
import XCTest
@testable import RhythmX

/// Finished cycles of given lengths, one archived block each, then a running cycle as the live events.
enum CycleFixture {
    struct Tag {
        /// Index of the cycle; the running one comes after the finished ones.
        let cycle: Int
        let day: Int
        let raw: String
        var level: TagIntensity?
    }

    static func make(_ lengths: [Int], runningStart: Date, tags: [Tag] = [],
                     calendar: Calendar = .current) -> (events: [Event], blocks: [ArchivedDataBlock]) {
        var start = calendar.date(byAdding: .day, value: -lengths.reduce(0, +), to: runningStart)!
        var groups: [[Event]] = []
        for (index, length) in (lengths + [28]).enumerated() {
            var events = CycleGenerator.events(startDate: start, cycleLength: length)
            for tag in tags where tag.cycle == index {
                let i = tag.day - 1
                events[i].tags = events[i].tags.isEmpty ? tag.raw : events[i].tags + ", \(tag.raw)"
                events[i].setIntensity(tag.level, for: tag.raw)
            }
            groups.append(events)
            start = calendar.date(byAdding: .day, value: length, to: start)!
        }
        let blocks = groups.dropLast().map { events in
            ArchivedDataBlock(date: events.last!.date, groupedEvents: Dictionary(grouping: events, by: \.eventType)
                .map { .init(eventType: $0.key, events: $0.value) })
        }
        return (groups.last!, Array(blocks))
    }

    /// Four finished cycles and the first 22 days of a fifth, logged about as in the design, for screenshots.
    static func rich(today: Date, calendar: Calendar = .current) -> (events: [Event], blocks: [ArchivedDataBlock]) {
        let low = EnergyHistory.fatigue.raw, high = EnergyHistory.increased.raw
        var tags: [Tag] = []
        func add(_ cycle: Int, _ day: Int, _ raws: String...) { tags += raws.map { Tag(cycle: cycle, day: day, raw: $0) } }
        for cycle in 0..<4 {
            tags += [2, 3].map { Tag(cycle: cycle, day: $0, raw: FlowInsights.flowTag, level: cycle == 3 ? .medium : .heavy) }
            add(cycle, 2, low, "Symptom:Poor Sleep", "Medication:Ibuprofen")
            add(cycle, 3, low, "Symptom:Cramps")
            for day in [8, 9, 11, 12, 13] { add(cycle, day, high) }
            add(cycle, 9, "Exercise:Run")
            add(cycle, 11, "Exercise:Light Walk")
            add(cycle, 15, high, "Exercise:Yoga")
            if cycle > 1 { add(cycle, 20, high, "Exercise:Light Walk") }
            add(cycle, 23, "Mood:Mood Swings")
            add(cycle, 24, low, "Mood:Stressed", "Symptom:Poor Sleep")
            add(cycle, 26, low, "Symptom:Poor Sleep")
            for day in 1...27 {
                let value = day < 15 ? 36.38 + 0.03 * sin(Double(day * 3 + cycle)) : day > 25 ? 36.6 : 36.68 + 0.03 * sin(Double(day * 2))
                add(cycle, day, "Basal Temp:\(String(format: "%.2f", value))")
            }
        }
        for day in 1...22 {
            let value = day < 14 ? 36.4 + 0.04 * sin(Double(day * 2)) : day == 14 ? 36.52 : 36.7 + 0.03 * sin(Double(day * 5))
            if day != 4 && day != 10 && day != 13 { add(4, day, "Basal Temp:\(String(format: "%.2f", value))") }
            if [1, 2, 3].contains(day) { add(4, day, FlowInsights.flowTag, "Symptom:Cramps") }
            if [1, 2, 20, 21].contains(day) { add(4, day, low) }
            if [17, 19, 20, 21, 22].contains(day) { add(4, day, "Mood:Mood Swings") }
        }
        return make([27, 29, 28, 28], runningStart: calendar.date(byAdding: .day, value: -21, to: calendar.startOfDay(for: today))!, tags: tags)
    }

    /// Six hours before a low day and seven and a half before a high one.
    static func sleep(for blocks: [ArchivedDataBlock], calendar: Calendar = .current) -> [Date: TimeInterval] {
        blocks.flatMap { $0.groupedEvents.flatMap(\.events) }.reduce(into: [:]) { result, event in
            if event.tags.contains(EnergyHistory.fatigue.raw) { result[calendar.startOfDay(for: event.date)] = 6.08 * 3600 }
            if event.tags.contains(EnergyHistory.increased.raw) { result[calendar.startOfDay(for: event.date)] = 7.58 * 3600 }
        }
    }
}

extension XCTestCase {
    /// Writes `view` as a PNG, at the window's size or `height` points tall, so a whole page can be seen at once. A page
    /// too tall for one image is written as `pages` images, scrolled in between.
    @MainActor
    func writeScreenshot<V: View>(_ view: V, style: UIUserInterfaceStyle, name: String, folder: URL, height: CGFloat? = nil, pages: Int = 1,
                                  wait: Double = 1.4) throws {
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow ?? ($0 as? UIWindowScene)?.windows.first }.first)
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = style
        let previous = window.rootViewController, frame = window.frame
        if let height { window.frame = CGRect(x: 0, y: 0, width: frame.width, height: height) }
        window.rootViewController = host
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        func scrollView(in view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView, scroll.contentSize.height > scroll.bounds.height { return scroll }
            return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
        }
        for page in 0..<pages {
            if page > 0, let scroll = scrollView(in: host.view) {
                let end = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
                scroll.contentOffset.y = min(scroll.contentOffset.y + scroll.bounds.height - 120, end)
                RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            }
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try XCTUnwrap(image.pngData()).write(to: folder.appendingPathComponent(pages > 1 ? "\(name)-\(page + 1).png" : "\(name).png"))
        }
        window.rootViewController = previous
        window.frame = frame
    }

    /// The folder for review screenshots; skips the test when none is asked for.
    func screenshotFolder() throws -> URL {
        guard let dir = ProcessInfo.processInfo.environment["RHYTHMX_SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("set TEST_RUNNER_RHYTHMX_SCREENSHOT_DIR to write review screenshots")
        }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

final class CycleOverviewTests: XCTestCase {
    private let calendar = Calendar.current
    private let today = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 9))!
    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))! }

    private func overview(_ lengths: [Int], day cycleDay: Int, tags: [CycleFixture.Tag] = [], mode: TrackingMode = .cycle) throws -> CycleOverview {
        let made = CycleFixture.make(lengths, runningStart: day(1 - cycleDay), tags: tags)
        let snapshot = PhaseWidgetSnapshot.make(events: made.events, archived: made.blocks, today: today)
        return try XCTUnwrap(CycleOverview.make(history: CycleHistory.make(events: made.events, archivedBlocks: made.blocks),
                                                events: made.events, snapshot: snapshot, mode: mode, today: today))
    }

    // MARK: Wheel

    func testTheWheelHasOneDayPerCycleDayWithAMoonForEachPhase() throws {
        let wheel = try overview([27, 29, 28, 28], day: 22).wheel
        XCTAssertEqual(wheel.count, 28)
        XCTAssertEqual(wheel.filter { $0.mark == .moon }.map(\.day), [3, 10, 16], "the drawing")
        XCTAssertEqual(wheel.filter { $0.mark == .today }.map(\.day), [22])
        XCTAssertEqual(wheel.filter { $0.mark == .hidden }.map(\.day), [2, 4, 9, 11, 15, 17, 21, 23])
        XCTAssertEqual(wheel.filter(\.isAhead).map(\.day), Array(23...28))
    }

    func testTheWheelFollowsAnyLengthAndKeepsTodayClearOfTheMoons() {
        for length in [20, 24, 28, 35, 45] {
            for today in 1...length {
                let wheel = CycleOverview.wheel(day: today, length: length)
                XCTAssertEqual(wheel.count, length)
                XCTAssertEqual(wheel.filter { $0.mark == .today }.map(\.day), [today])
                XCTAssertFalse(wheel.contains { $0.mark == .moon && abs($0.day - today) < 2 }, "\(today) of \(length)")
            }
        }
    }

    func testALateDayStaysOnTheWheel() {
        let wheel = CycleOverview.wheel(day: 31, length: 28)
        XCTAssertEqual(wheel.count, 31)
        XCTAssertEqual(wheel.last?.mark, .today)
        XCTAssertEqual(wheel.last?.phase, .luteal)
    }

    // MARK: Words

    func testTheDiscSaysWhenThePeriodMayStart() throws {
        let normal = try overview([28, 28, 28], day: 22)
        XCTAssertEqual(normal.phaseLine, "Luteal, estimated")
        XCTAssertEqual(normal.periodLine, "Period in about 7 days")
        XCTAssertEqual(try overview([28, 28, 28], day: 28).periodLine, "Period may start tomorrow")
        XCTAssertEqual(try overview([28, 28, 28], day: 29).periodLine, "Period may start today")
        XCTAssertEqual(try overview([28, 28, 28], day: 31).periodLine, "2 days later than estimated")
        XCTAssertEqual(try overview([28, 28, 28], day: 2).phaseLine, "Menstrual", "she logged it")
    }

    // MARK: Coming up

    /// A chosen 28 days and a positive test on day 22: ovulation on day 23, not on day 16.
    func testOvulationFollowsATestAndIsLeftOutWhenHidden() throws {
        let made = CycleFixture.make([28, 28, 28], runningStart: day(-21))
        var events = made.events
        let index = try XCTUnwrap(events.firstIndex { calendar.isDate($0.date, inSameDayAs: day(0)) })
        events[index].tags = "Planning:Ovulation Test Positive"
        events = RunningCycleEstimate.apply(events: events, estimate: RunningCycleEstimate(start: day(-21), length: 28, isChosen: true))
        let history = CycleHistory.make(events: events, archivedBlocks: made.blocks)
        let snapshot = PhaseWidgetSnapshot.make(events: events, archived: made.blocks, today: today)
        func make(hides: Bool) throws -> CycleOverview {
            try XCTUnwrap(CycleOverview.make(history: history, events: events, snapshot: snapshot, mode: .cycle, today: today, hidesOvulation: hides))
        }
        let overview = try make(hides: false)
        XCTAssertEqual(overview.upcoming.first { $0.kind == .ovulation }?.date, day(1))
        XCTAssertEqual(overview.wheel.filter { $0.phase == .ovulation }.map(\.day), [22, 23, 24])
        XCTAssertNil(try make(hides: true).upcoming.first { $0.kind == .ovulation })
    }

    private func moods(_ cycles: Range<Int>) -> [CycleFixture.Tag] { cycles.map { .init(cycle: $0, day: 23, raw: "Mood:Mood Swings") } }

    func testComingUpIsSortedByDateWithHerUsualDaysThePeriodAndOvulation() throws {
        let rows = try overview([28, 28, 28, 28], day: 22, tags: moods(0..<4)).upcoming
        XCTAssertEqual(rows.map(\.title), ["Your usual Mood Swings days", "Period may start", "Ovulation may be near"])
        XCTAssertEqual(rows.map(\.date), [day(1), day(7), day(22)])
        XCTAssertEqual(rows[0].detail, "4 of your last 4 cycles")
        XCTAssertEqual(rows[1].detail, "Like your last 4 cycles")
        XCTAssertEqual(rows[2].detail, "Estimate only")
    }

    func testThePeriodSaysHowFarHerCyclesWereFromTheEstimate() throws {
        func detail(_ lengths: [Int]) throws -> String? { try overview(lengths, day: 22).upcoming.first { $0.kind == .period }?.detail }
        XCTAssertEqual(try detail([27, 29, 28, 28]), "Give or take 1 day, from your cycles")
        XCTAssertEqual(try detail([24, 27, 34, 27]), "Give or take 6 days, from your cycles")
        XCTAssertEqual(try detail([27, 29]), "Estimate only", "too few cycles")
        XCTAssertEqual(try detail([28, 28, 120]), "Estimate only", "a gap that may be skipped logging does not count")
    }

    func testUsualDaysNeedThreeCyclesAndNeverNameWhatMustStayPrivate() throws {
        XCTAssertFalse(try overview([28, 28, 28, 28], day: 22, tags: moods(0..<2)).upcoming.contains { $0.kind == .symptom("Mood Swings") })
        XCTAssertFalse(try overview([28, 28], day: 22, tags: moods(0..<2)).upcoming.contains { $0.kind == .symptom("Mood Swings") })
        for raw in ["Medication:Ibuprofen", "Intimacy:Sex", "Symptom:My own words", "Symptom:Flow"] {
            let tags = (0..<4).map { CycleFixture.Tag(cycle: $0, day: 24, raw: raw) }
            XCTAssertEqual(try overview([28, 28, 28, 28], day: 22, tags: tags).upcoming.map(\.kind), [.period, .ovulation], raw)
        }
    }

    func testUsualDaysPastThisCycleMoveToTheNextOne() throws {
        let cramps = (0..<3).map { CycleFixture.Tag(cycle: $0, day: 2, raw: "Symptom:Cramps") }
        let rows = try overview([28, 28, 28], day: 22, tags: cramps).upcoming
        XCTAssertEqual(rows.map(\.title), ["Period may start", "Your usual Cramps days", "Ovulation may be near"])
        XCTAssertEqual(rows[1].date, day(8))
    }

    func testOvulationComesFromThisCycleWhileItIsAhead() throws {
        let rows = try overview([28, 28, 28], day: 6).upcoming
        XCTAssertEqual(rows.map(\.kind), [.ovulation, .period])
        XCTAssertEqual(rows[0].date, day(10), "day 16 of 28")
    }

    func testALatePeriodIsSaidPlainlyWithNothingEstimatedAfterIt() throws {
        let rows = try overview([28, 28, 28, 28], day: 31, tags: moods(0..<4)).upcoming
        XCTAssertEqual(rows.map(\.title), ["Your period is 2 days later than estimated"])
        XCTAssertNil(rows[0].date)
    }

    func testTheFertileWindowIsForPlanningOnly() throws {
        XCTAssertFalse(try overview([28, 28, 28], day: 2).upcoming.contains { $0.kind == .fertile })
        let ahead = try overview([28, 28, 28], day: 2, mode: .planning).upcoming
        XCTAssertEqual(ahead.first?.title, "Your fertile window may open")
        XCTAssertEqual(ahead.first?.detail, "Estimate only")
        XCTAssertNotNil(ahead.first?.date)
        let open = try overview([28, 28, 28], day: 12, mode: .planning).upcoming
        XCTAssertEqual(open.first?.title, "You may be in your fertile window")
    }

    // MARK: This cycle

    func testThisCycleSoFarCountsDaysAndNamesTheMostLoggedTags() throws {
        let tags: [CycleFixture.Tag] = [
            .init(cycle: 0, day: 1, raw: "Symptom:Flow"), .init(cycle: 0, day: 1, raw: "Medication:Ibuprofen"),
            .init(cycle: 0, day: 2, raw: "Symptom:Flow"), .init(cycle: 0, day: 2, raw: "Medication:Ibuprofen"),
            .init(cycle: 0, day: 3, raw: "Medication:Ibuprofen"), .init(cycle: 0, day: 4, raw: "Mood:Calm"),
        ]
        let result = try overview([], day: 5, tags: tags)
        XCTAssertEqual(result.soFar.map(\.count), [2, 2, 1, 1, 0])
        XCTAssertEqual(result.soFarLine, "You logged on 4 of 5 days. Most often: Flow and Calm.")
        XCTAssertEqual(try overview([], day: 5).soFarLine, "Nothing logged yet this cycle.")
        XCTAssertEqual(try overview([], day: 1, tags: [tags[0]]).soFarLine, "You logged on 1 of 1 day. Most often: Flow.")
    }

    func testCyclesNeededIsSaidPlainly() throws {
        XCTAssertEqual(CycleHistory.neededLine(finished: 0, then: "Then it shows."), "3 more finished cycles to go. Then it shows.")
        XCTAssertEqual(CycleHistory.neededLine(finished: 2, then: "Then it shows."), "1 more finished cycle to go. Then it shows.")
        XCTAssertEqual(try overview([27, 29], day: 22).bars.map(\.length), [27, 29])
    }

    /// Your cycle writes light and heavy days under its bars, so each finished cycle must match one.
    @MainActor
    func testAFertileDayFromAnEarlierCycleShadesNothing() throws {
        let made = CycleFixture.make([28, 28], runningStart: day(-9))
        let facts = InsightFacts.make(events: made.events, archivedBlocks: made.blocks, mode: .planning, today: today)
        func chart(marked: Int) throws -> InsightDetailContent.Chart {
            let overrides = FertileOverrides(added: [FertileWindow.dayKey(day(marked))], hidesEstimate: true)
            return TodayView.detailModel(
                tile: try XCTUnwrap(TemplateInsightWriter.cycleDay(facts)), mode: .planning, events: made.events, archivedBlocks: made.blocks,
                insights: nil, facts: facts, snapshot: PhaseWidgetSnapshot.make(events: made.events, archived: made.blocks, today: today),
                hotFlashWeeks: [], sharerName: "", today: today, overrides: overrides).content.chart
        }
        XCTAssertEqual(try chart(marked: -50), .hormones(day: 10, length: 28, fertileBand: nil))
        XCTAssertEqual(try chart(marked: 2), .hormones(day: 10, length: 28, fertileBand: 12...12))
    }

    @MainActor
    func testYourCycleSheetCarriesHerFlow() throws {
        let now = Date()
        let rich = CycleFixture.rich(today: now)
        let facts = InsightFacts.make(events: rich.events, archivedBlocks: rich.blocks, mode: .cycle, today: now)
        let model = TodayView.detailModel(
            tile: try XCTUnwrap(TemplateInsightWriter.cycleDay(facts)), mode: .cycle, events: rich.events, archivedBlocks: rich.blocks,
            insights: nil, facts: facts, snapshot: PhaseWidgetSnapshot.make(events: rich.events, archived: rich.blocks, today: now),
            hotFlashWeeks: [], sharerName: "", today: now)
        let flow = try XCTUnwrap(model.flow)
        XCTAssertEqual(PeriodSign.heavy.yourLine(flow), "You: 3 of your last 4")
        XCTAssertEqual(flow.cycles.map(\.start), try XCTUnwrap(model.overview).bars.map(\.start))
    }
}
