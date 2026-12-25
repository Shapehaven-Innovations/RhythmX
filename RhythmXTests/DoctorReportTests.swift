import PDFKit
import XCTest
@testable import RhythmX

/// Task 14: the Doctor Report numbers and its one-page PDF. Cycle data only, a Menopause variant on request,
/// and nothing typed into the name or birth date fields is ever stored.
@MainActor
final class DoctorReportTests: XCTestCase {
    private let calendar = Calendar.current
    private let today = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 14))!

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func block(start: Date, length: Int, mode: TrackingMode? = nil, tags: String = "") -> ArchivedDataBlock {
        var events = CycleGenerator.events(startDate: start, cycleLength: length)
        if !tags.isEmpty { events[0].tags = tags }
        let grouped = Dictionary(grouping: events, by: { $0.eventType })
            .map { ArchivedDataBlock.PhaseEvents(eventType: $0.key, events: $0.value) }
        return ArchivedDataBlock(date: start, groupedEvents: grouped, mode: mode)
    }

    private func block(events: [Event], mode: TrackingMode? = nil) -> ArchivedDataBlock {
        let grouped = Dictionary(grouping: events, by: { $0.eventType })
            .map { ArchivedDataBlock.PhaseEvents(eventType: $0.key, events: $0.value) }
        return ArchivedDataBlock(date: events.map(\.date).min() ?? today, groupedEvents: grouped, mode: mode)
    }

    private func menstrual(_ day: Date) -> Event {
        Event(eventType: .menstrual, date: day, note: "")
    }

    private func report(events: [Event] = [], blocks: [ArchivedDataBlock] = [], mode: TrackingMode = .cycle) -> DoctorReport {
        DoctorReportBuilder.make(events: events, archivedBlocks: blocks, mode: mode, today: today)
    }

    private func pageText(_ data: Data) throws -> String {
        let doc = try XCTUnwrap(PDFDocument(data: data), "renderer output is a PDF")
        XCTAssertEqual(doc.pageCount, 1, "the report is one page")
        return try XCTUnwrap(doc.page(at: 0)?.string)
    }

    // MARK: - Numbers

    func testNeedsTwoCompletedCyclesElseHasEnoughDataFalse() {
        // A cycle is complete once the next period has started.
        let current = CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28)
        XCTAssertFalse(report(events: current).hasEnoughData, "a running cycle is not a completed one")
        XCTAssertFalse(report(events: current, blocks: [block(start: date(2026, 9, 7), length: 28)]).hasEnoughData,
                       "one completed cycle is not enough")
        XCTAssertFalse(report(blocks: [block(start: date(2026, 8, 10), length: 28),
                                       block(start: date(2026, 9, 7), length: 28)]).hasEnoughData,
                       "the last archived block has no next period start, so only one cycle is complete")
        XCTAssertTrue(report(events: current, blocks: [block(start: date(2026, 8, 10), length: 28),
                                                       block(start: date(2026, 9, 7), length: 28)]).hasEnoughData)
    }

    func testCycleLengthsAndAveragesFromArchive() throws {
        // Stored out of order: the report lists them oldest first. The running cycle closes the last archived one.
        let blocks = [block(start: date(2026, 8, 11), length: 30),
                      block(start: date(2026, 7, 14), length: 28),
                      block(start: date(2026, 9, 10), length: 26)]
        let current = CycleGenerator.events(startDate: date(2026, 10, 6), cycleLength: 28)
        let r = report(events: current, blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [28, 30, 26])
        XCTAssertEqual(r.cycleStarts, [date(2026, 7, 14), date(2026, 8, 11), date(2026, 9, 10)])
        XCTAssertEqual(try XCTUnwrap(r.averageCycle), 28, accuracy: 0.001)
        XCTAssertEqual(r.shortestCycle, 26)
        XCTAssertEqual(r.longestCycle, 30)
        XCTAssertEqual(r.lastPeriodStart, date(2026, 10, 6))
        XCTAssertEqual(r.periodStarts, [date(2026, 7, 14), date(2026, 8, 11), date(2026, 9, 10), date(2026, 10, 6)])
        XCTAssertTrue(r.longCycleIndexes.isEmpty)
    }

    func testShortArchivedBlockDoesNotPrintAOneDayCycle() {
        // Archived after logging only the first period day: the old logged-span length was 1.
        let blocks = [block(events: [menstrual(date(2026, 8, 10))]),
                      block(start: date(2026, 9, 7), length: 28)]
        let current = CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28)
        let r = report(events: current, blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [28, 28])
        XCTAssertFalse(r.cycleLengths.contains(1))
        XCTAssertTrue(r.hasEnoughData)
    }

    func testCycleLengthIsStartToStartNotLoggedSpan() throws {
        // Only ten days logged in the first block, but the next period began 30 days after the first.
        let partial = Array(CycleGenerator.events(startDate: date(2026, 8, 10), cycleLength: 28).prefix(10))
        let blocks = [block(events: partial), block(start: date(2026, 9, 9), length: 28)]
        let current = CycleGenerator.events(startDate: date(2026, 10, 7), cycleLength: 28)
        let r = report(events: current, blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [30, 28])
        XCTAssertEqual(try XCTUnwrap(r.averageCycle), 29, accuracy: 0.001)
    }

    func testRunningCycleHasNoLength() {
        let blocks = [block(start: date(2026, 8, 10), length: 28), block(start: date(2026, 9, 7), length: 28)]
        let current = CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28)
        let r = report(events: current, blocks: blocks)
        XCTAssertEqual(r.cycleLengths.count, 2, "10/5 opens the running cycle; it has no length")
        XCTAssertEqual(r.cycleStarts, [date(2026, 8, 10), date(2026, 9, 7)])
        XCTAssertEqual(report(events: current).cycleLengths, [], "only a running cycle")
    }

    func testBlockWithoutPeriodIsSkippedAndAdjacentStartsAreOneRun() {
        let noPeriod = block(events: [Event(eventType: .follicular, date: date(2026, 8, 25), note: "")])
        // A spotting break inside one period: 9/7, 9/8, then 9/10. One run, one start.
        let split = block(events: [menstrual(date(2026, 9, 7)), menstrual(date(2026, 9, 8)), menstrual(date(2026, 9, 10)),
                                   Event(eventType: .luteal, date: date(2026, 9, 25), note: "")])
        let blocks = [block(start: date(2026, 8, 10), length: 28), noPeriod, split]
        let current = CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28)
        let r = report(events: current, blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [28, 28])
        XCTAssertEqual(r.periodStarts, [date(2026, 8, 10), date(2026, 9, 7), date(2026, 10, 5)])
    }

    func testGapBetweenStartsIsOneLongCycle() {
        // Nothing logged between the February block and June: start to start is one long cycle.
        let blocks = [block(start: date(2026, 2, 2), length: 28), block(start: date(2026, 6, 1), length: 28)]
        let current = CycleGenerator.events(startDate: date(2026, 6, 29), cycleLength: 28)
        let r = report(events: current, blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [119, 28])
        XCTAssertEqual(r.longCycleIndexes, [0])
        XCTAssertEqual(r.averageCycle, 28, "119 days may only be a period that was not logged")
        XCTAssertEqual(r.longestCycle, 28)
        XCTAssertTrue(r.hasLongGap)
        XCTAssertFalse(r.hasEnoughData, "an average needs two cycles that are not gaps")
    }

    func testChartAndAverageBothUseTheLastSixCycles() throws {
        var blocks: [ArchivedDataBlock] = []
        var start = date(2025, 12, 1)
        for length in [20, 21, 22, 23, 24, 25, 26, 27] {
            blocks.append(block(start: start, length: length))
            start = calendar.date(byAdding: .day, value: length, to: start)!
        }
        let r = report(events: [menstrual(start)], blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [22, 23, 24, 25, 26, 27], "the last six, oldest first")
        XCTAssertEqual(try XCTUnwrap(r.averageCycle), 24.5, accuracy: 0.001, "the same cycles as the chart")
        XCTAssertEqual(r.periodStarts.count, 9, "every period start is listed, the running cycle's too")
    }

    func testCurrentCyclePeriodStartIsListed() {
        let blocks = [block(start: date(2026, 8, 10), length: 28), block(start: date(2026, 9, 7), length: 28)]
        let current = CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28)
        let r = report(events: current, blocks: blocks)
        XCTAssertEqual(r.periodStarts, [date(2026, 8, 10), date(2026, 9, 7), date(2026, 10, 5)])
        XCTAssertEqual(r.cycleLengths, [28, 28], "the running cycle has no length yet")
    }

    func testCyclesOutsideTheUsualRangeAreMarked() {
        let blocks = [block(start: date(2026, 5, 1), length: 24),
                      block(start: date(2026, 5, 25), length: 23),
                      block(start: date(2026, 6, 17), length: 38),
                      block(start: date(2026, 7, 25), length: 39)]
        let r = report(events: [menstrual(date(2026, 9, 2))], blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [24, 23, 38, 39])
        XCTAssertEqual(r.longCycleIndexes, [3], "exactly 38 is not long")
        XCTAssertEqual(r.shortCycleIndexes, [1], "exactly 24 is not short")
    }

    func testTopSymptomsOnlySymptomCategory() {
        let blocks = [block(start: date(2026, 8, 10), length: 28, tags: "Symptom:Cramps, Mood:Irritable, Symptom:Headache"),
                      block(start: date(2026, 9, 7), length: 28, tags: "Symptom:Cramps, Other:Poor Sleep, Menopause:Hot Flashes")]
        var current = CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28)
        current[1].tags = "Symptom:Cramps, Symptom:Bloating, Mood:Irritable"
        current[2].tags = "Symptom:Headache, Symptom:Fatigue, Symptom:Nausea, Symptom:Back Pain, Symptom:Spotting"
        let r = report(events: current, blocks: blocks)

        XCTAssertEqual(r.topSymptoms.count, 6, "up to six")
        XCTAssertEqual(r.topSymptoms.first, SymptomCount(label: "Cramps", count: 3))
        XCTAssertEqual(r.topSymptoms[1], SymptomCount(label: "Headache", count: 2))
        XCTAssertEqual(r.topSymptoms.dropFirst(2).map(\.count), [1, 1, 1, 1], "ties sort by label")
        XCTAssertEqual(r.topSymptoms.dropFirst(2).map(\.label), ["Back Pain", "Bloating", "Fatigue", "Nausea"])
        let labels = r.topSymptoms.map(\.label)
        XCTAssertFalse(labels.contains("Irritable"), "a Mood tag is not a symptom")
        XCTAssertFalse(labels.contains("Poor Sleep"))
        XCTAssertFalse(labels.contains("Hot Flashes"))
    }

    func testMenopauseDataNeverReachesTheCycleReport() {
        let blocks = [block(start: date(2026, 8, 10), length: 28),
                      block(start: date(2026, 9, 7), length: 28),
                      block(start: date(2026, 9, 20), length: 60, mode: .menopause, tags: "Symptom:Cramps")]
        let carrier = Event(eventType: .follicular, date: date(2026, 10, 13), note: "", tags: "Symptom:Cramps, Menopause:Hot Flashes", mode: .menopause)
        let menopausePeriod = Event(eventType: .menstrual, date: date(2026, 9, 25), note: "", mode: .menopause)
        let r = report(events: [carrier, menopausePeriod, menstrual(date(2026, 10, 5))], blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [28, 28], "a menopause block or period day is not a cycle start")
        XCTAssertFalse(r.periodStarts.contains(date(2026, 9, 20)))
        XCTAssertFalse(r.periodStarts.contains(date(2026, 9, 25)))
        XCTAssertTrue(r.longCycleIndexes.isEmpty)
        XCTAssertTrue(r.topSymptoms.isEmpty, "symptoms logged in Menopause mode stay out of the cycle report")
        XCTAssertNil(r.menopause)
        XCTAssertEqual(report(events: [carrier, menstrual(date(2026, 10, 5))], blocks: blocks, mode: .planning).cycleLengths, [28, 28],
                       "Planning reads cycle data")
    }

    // MARK: - Cycle table

    func testRowsCountOnlyWhatWasLogged() throws {
        var events = CycleGenerator.events(startDate: date(2026, 9, 7), cycleLength: 28)
        let flow = FlowInsights.flowTag
        for (offset, level) in [(0, TagIntensity.heavy), (1, .heavy), (2, .medium), (3, .light), (15, .light)] {
            events[offset].tags = flow
            events[offset].setIntensity(level, for: flow)
        }
        events[0].tags += ", Symptom:Cramps, Symptom:Back Pain"
        events[13].tags = "Symptom:Spotting, Other:Mild Cramping"
        var current = CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28)
        current[2].tags = "Symptom:Cramps"
        current[20].tags = "Symptom:Cramps"

        let r = report(events: current, blocks: [block(events: events)])
        XCTAssertEqual(r.cycles, [
            CycleRow(start: date(2026, 9, 7), length: 28, flowDays: 4, heavyDays: 2, lightDays: 1, otherBleeding: [14, 16], painDays: 2),
            CycleRow(start: date(2026, 10, 5), length: nil, flowDays: 0, heavyDays: 0, lightDays: 0, otherBleeding: [], painDays: 1),
        ], "generated period days are not flow, and a day after today does not count")
        XCTAssertFalse(r.topSymptoms.contains { ["Flow", "Spotting"].contains($0.label) }, "bleeding is not a symptom")
        XCTAssertEqual(r.topSymptoms.first, SymptomCount(label: "Cramps", count: 2))
    }

    func testACorrectedStartAndAMenopauseStretchAreNotCycles() {
        let blocks = [block(start: date(2026, 1, 1), length: 28), block(events: [menstrual(date(2026, 1, 29))]),
                      block(start: date(2026, 2, 7), length: 28)]
        let meno = Event(eventType: .follicular, date: date(2026, 5, 1), note: "", tags: "Menopause:Hot Flashes", mode: .menopause)
        let r = report(events: [meno, menstrual(date(2026, 9, 1)), menstrual(date(2026, 9, 29))], blocks: blocks)
        XCTAssertEqual(r.cycleLengths, [37, 28], "Jan 29 was logged again on Feb 7, and Feb 7 to Sep 1 was tracked in Menopause mode")
    }

    func testAShortCycleSheConfirmedStaysInTheReport() {
        let first = block(start: date(2026, 1, 1), length: 28)
        let short = block(events: Array(CycleGenerator.events(startDate: date(2026, 1, 29), cycleLength: 28).prefix(12)))
        let r = report(events: [menstrual(date(2026, 2, 10))], blocks: [first, short])
        XCTAssertEqual(r.cycleLengths, [28, 12])
    }

    func testARestoredDuplicateCountsOnce() throws {
        let entry = Event(eventType: .follicular, date: date(2026, 10, 13), note: "", tags: "Menopause:Hot Flashes", mode: .menopause)
        let m = try XCTUnwrap(report(events: [entry], blocks: [block(events: [entry], mode: .menopause)], mode: .menopause).menopause)
        XCTAssertEqual(m.hotFlashesPerWeek.reduce(0, +), 1)
        let text = try pageText(DoctorReportPDFRenderer(today: today).renderMenopause(m, paper: .letter, name: nil, birthDate: nil))
        XCTAssertEqual(m.monthsText, "-", "no period was ever logged")
        XCTAssertTrue(text.contains("Bleeding logged, last 12 months"), text)
    }

    func testMedicinesFollowTheirSwitch() throws {
        let blocks = [tagged(start: date(2026, 9, 7), length: 28, [0: "Medication:Ibuprofen", 1: "Medication:Ibuprofen, Medication:Iron Supplement"])]
        let current = CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28)
        XCTAssertEqual(report(events: current, blocks: blocks).medicines,
                       [SymptomCount(label: "Ibuprofen", count: 2), SymptomCount(label: "Iron Supplement", count: 1)])
        let off = DoctorReportBuilder.make(events: current, archivedBlocks: blocks, mode: .cycle, today: today, includeMedicines: false)
        XCTAssertNil(off.medicines)
        let text = try pageText(DoctorReportPDFRenderer(today: today).render(off, paper: .letter, name: nil, birthDate: nil))
        XCTAssertFalse(text.contains("Ibuprofen"))
        XCTAssertFalse(text.contains("Medicines"))
    }

    func testPainAndSpottingAfterSexFollowTheSexualActivitySwitch() throws {
        let current = taggedEvents(start: date(2026, 10, 5), length: 28, [3: "Intimacy:Painful Sex, Intimacy:Spotting After Sex"])
        let sex = try XCTUnwrap(report(events: current).sexualActivity)
        XCTAssertEqual([sex.totalDays, sex.painfulDays, sex.spottingAfterDays], [0, 1, 1])
        XCTAssertTrue(sex.hasData)
        let off = DoctorReportBuilder.make(events: current, archivedBlocks: [], mode: .cycle, today: today, includeSexualActivity: false)
        for text in try pages(DoctorReportPDFRenderer(today: today).render(off, paper: .letter, name: nil, birthDate: nil)) {
            XCTAssertFalse(text.contains("after sex"))
        }
    }

    func testMenopauseReportListsBleedingAndFindsAnArchivedLastPeriod() throws {
        let old = tagged(start: date(2025, 1, 6), length: 28, [0: "Symptom:Flow"])
        let entry = Event(eventType: .follicular, date: date(2026, 9, 30), note: "", tags: "Symptom:Spotting, Medication:Vitamin D", mode: .menopause)
        let m = try XCTUnwrap(report(events: [entry], blocks: [old], mode: .menopause).menopause)
        XCTAssertEqual(m.bleedingDays, [date(2026, 9, 30)], "after the last period, not the period itself")
        XCTAssertEqual(m.medicines, [SymptomCount(label: "Vitamin D", count: 1)])
        XCTAssertEqual(m.lastPeriod, date(2025, 1, 6), "the logged start, found in an archived cycle, not the last filled-in day")
        XCTAssertEqual(m.monthsSinceLastPeriod, 21)
        let text = try pageText(DoctorReportPDFRenderer(today: today).renderMenopause(m, paper: .letter, name: nil, birthDate: nil))
        XCTAssertTrue(text.contains("1 day with Flow or Spotting"), text)
    }

    /// The fullest page in every size, and PNGs for review when a folder is given.
    func testTheFullestReportKeepsItsFooterClear() throws {
        let tags = ["Cramps", "Headache", "Fatigue", "Nausea", "Bloating", "Breast Tenderness"].map { "Symptom:\($0)" }
            + ["Ibuprofen", "Naproxen", "Birth Control", "Iron Supplement", "Magnesium", "Vitamin D", "Acetaminophen", "Custom"].map { "Medication:\($0)" }
        var blocks: [ArchivedDataBlock] = []
        var start = date(2025, 10, 1)
        for (index, length) in [27, 200, 23, 41, 30, 26].enumerated() {
            var events = CycleGenerator.events(startDate: start, cycleLength: min(length, 28))
            events[0].tags = (["Symptom:Flow"] + tags).joined(separator: ", ")
            events[0].setIntensity(.heavy, for: "Symptom:Flow")
            events[1].tags = "Symptom:Flow, Symptom:Cramps, Medication:Ibuprofen"
            events[1].setIntensity(index == 2 ? .light : .heavy, for: "Symptom:Flow")
            if index > 1 { for day in 12..<(13 + index) { events[day].tags = "Symptom:Spotting" } }
            blocks.append(block(events: events))
            start = calendar.date(byAdding: .day, value: length, to: start)!
        }
        let current = CycleGenerator.events(startDate: start, cycleLength: 28)
        let cycle = report(events: current, blocks: blocks)
        let hot = (0..<40).map { Event(eventType: .follicular, date: calendar.date(byAdding: .day, value: -$0, to: today)!, note: "",
                                       tags: "Menopause:Hot Flashes, Menopause:Poor Sleep, \(tags.dropFirst(6).joined(separator: ", ")), Symptom:Spotting", mode: .menopause) }
        let menopause = report(events: hot, blocks: blocks, mode: .menopause)
        let dir = ProcessInfo.processInfo.environment["RHYTHMX_SCREENSHOT_DIR"]
            .flatMap { $0.isEmpty ? nil : $0 }.map { URL(fileURLWithPath: $0, isDirectory: true) }
        for (kind, item) in [("cycle", cycle), ("menopause", menopause)] {
            for paper in PaperSize.allCases {
                for orientation in PaperSize.Orientation.allCases {
                    let data = DoctorReportPDFRenderer(today: today).render(item, paper: paper, orientation: orientation, name: "Jane Example", birthDate: date(1990, 1, 1))
                    let page = try XCTUnwrap(PDFDocument(data: data)?.page(at: 0))
                    let bounds = page.bounds(for: .mediaBox)
                    let text = (page.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
                    // The end of the medicines list: cut off when the page is too short for it.
                    XCTAssertTrue(text.contains(kind == "cycle" ? "1 more medicine is not listed" : "and 1 more"),
                                  "\(kind) \(paper.rawValue) \(orientation.rawValue): \(text.suffix(300))")
                    let name = "report-\(kind)-\(paper.rawValue)-\(orientation.rawValue)"
                    // Nothing but the rule sits between the content and the disclaimer; PDF y runs upward.
                    let gap = CGRect(x: 0, y: PDFDrawing.margin + 15, width: bounds.width, height: 10)
                    XCTAssertEqual((page.selection(for: gap)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines), "", name)
                    if let dir {
                        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        let image = page.thumbnail(of: CGSize(width: bounds.width * 2, height: bounds.height * 2), for: .mediaBox)
                        try image.pngData()?.write(to: dir.appendingPathComponent("\(name).png"))
                    }
                }
            }
        }
    }

    // MARK: - Menopause variant

    func testMenopauseVariantUsesMenopauseData() throws {
        let blocks = [block(start: date(2026, 1, 5), length: 28), block(start: date(2026, 2, 2), length: 28)]
        let lastPeriod = Event(eventType: .menstrual, date: date(2026, 3, 14), note: "")
        func carrier(daysAgo: Int, _ tags: String) -> Event {
            Event(eventType: .follicular, date: calendar.date(byAdding: .day, value: -daysAgo, to: today)!, note: "", tags: tags, mode: .menopause)
        }
        let events = [lastPeriod,
                      carrier(daysAgo: 0, "Menopause:Hot Flashes, Menopause:Hot Flashes, Menopause:Night Sweats, Menopause:Poor Sleep"),
                      carrier(daysAgo: 8, "Menopause:Hot Flashes, Other:Poor Sleep"),
                      carrier(daysAgo: 20, "Menopause:Night Sweats")]
        let r = report(events: events, blocks: blocks, mode: .menopause)
        let m = try XCTUnwrap(r.menopause, "Menopause mode builds the variant")
        XCTAssertEqual(m.lastPeriod, date(2026, 3, 14))
        XCTAssertEqual(m.monthsSinceLastPeriod, MenopauseInsights.make(events: events, today: today).monthsSinceLastPeriod)
        XCTAssertEqual(m.monthsSinceLastPeriod, 7)
        XCTAssertEqual(m.hotFlashesPerWeek, [0, 0, 0, 0, 0, 0, 1, 2], "oldest week first; same-day repeats count each")
        XCTAssertEqual(m.nightSweatsPerWeek, [0, 0, 0, 0, 0, 1, 0, 1])
        XCTAssertEqual(m.poorSleepPerWeek, [0, 0, 0, 0, 0, 0, 1, 1], "the older Other:Poor Sleep spelling counts too")
        XCTAssertTrue(m.hasData)

        let text = try pageText(DoctorReportPDFRenderer().render(r, paper: .a4, name: nil, birthDate: nil))
        XCTAssertTrue(text.contains("Months since last period"), text)
        XCTAssertTrue(text.contains("Hot flashes"))
        XCTAssertTrue(text.contains("Night sweats"))
        XCTAssertTrue(text.contains("Poor sleep"))
        XCTAssertTrue(text.contains("Tracking tool, not medical advice."))
        XCTAssertFalse(text.contains("Average cycle"), "the menopause variant has no cycle statistics")
    }

    // MARK: - Skin and sexual activity

    /// A cycle block whose generated events carry tags at the given day offsets.
    private func tagged(start: Date, length: Int, _ tags: [Int: String], mode: TrackingMode? = nil) -> ArchivedDataBlock {
        block(events: taggedEvents(start: start, length: length, tags), mode: mode)
    }

    private func taggedEvents(start: Date, length: Int, _ tags: [Int: String]) -> [Event] {
        var events = CycleGenerator.events(startDate: start, cycleLength: length)
        for (offset, value) in tags { events[offset].tags = value }
        return events
    }

    /// Two archived cycles with skin logs on the chin (and a legacy acne day), sex logged in both and in the
    /// running cycle. Menstrual has 6 skin-logged days (5 on the chin flared), follicular 3 (all Clear).
    private func skinAndSexReport(mode: TrackingMode = .cycle, includeSkin: Bool = true,
                                  includeSexualActivity: Bool = true) -> DoctorReport {
        let blocks = [
            tagged(start: date(2026, 8, 10), length: 28, [0: "Skin:Chin/Acne/Red", 1: "Skin:Chin/Acne/Red", 2: "Skin:Chin/Acne+Breakout/Red",
                                                         5: "Skin:Chin/Clear", 6: "Skin:Chin/Clear", 7: "Skin:Chin/Clear",
                                                         14: "Intimacy:Sex, Planning:Intercourse"]),
            tagged(start: date(2026, 9, 7), length: 28, [0: "Skin:Chin/Acne", 1: "Skin:Chin/Acne/Pink", 2: "Other:Acne",
                                                        20: "Planning:Intercourse"])
        ]
        let current = taggedEvents(start: date(2026, 10, 5), length: 28, [3: "Intimacy:Sex"])
        return DoctorReportBuilder.make(events: current, archivedBlocks: blocks, mode: mode, today: today,
                                        includeSkin: includeSkin, includeSexualActivity: includeSexualActivity)
    }

    private func pages(_ data: Data) throws -> [String] {
        let doc = try XCTUnwrap(PDFDocument(data: data), "renderer output is a PDF")
        return (0..<doc.pageCount).map { doc.page(at: $0)?.string ?? "" }
    }

    func testSkinAndSexualActivitySectionsFollowTheSwitches() {
        let both = skinAndSexReport()
        XCTAssertNotNil(both.skin, "both switches default to on")
        XCTAssertNotNil(both.sexualActivity)
        XCTAssertNil(skinAndSexReport(includeSkin: false).skin)
        XCTAssertNotNil(skinAndSexReport(includeSkin: false).sexualActivity)
        XCTAssertNil(skinAndSexReport(includeSexualActivity: false).sexualActivity)
        XCTAssertNotNil(skinAndSexReport(includeSexualActivity: false).skin)
        let none = skinAndSexReport(includeSkin: false, includeSexualActivity: false)
        XCTAssertNil(none.skin)
        XCTAssertNil(none.sexualActivity)
        XCTAssertEqual(none.cycleLengths, both.cycleLengths, "existing sections are unchanged")
        XCTAssertEqual(none.hasEnoughData, both.hasEnoughData)
    }

    func testSkinPhaseTableFromSkinStats() throws {
        let skin = try XCTUnwrap(skinAndSexReport().skin)
        XCTAssertEqual(skin.loggedDays, 9)
        XCTAssertEqual(skin.cyclesCovered, 2)
        XCTAssertTrue(skin.hasPhaseData)
        XCTAssertEqual(skin.areas.map(\.area), [.chin, .face], "flared areas in SkinStats order, Face (unspecified) last")

        let chin = skin.areas[0]
        XCTAssertEqual(chin.loggedDays, 8, "Clear days count as logged for the area")
        XCTAssertEqual(chin.flareDays, 5)
        XCTAssertEqual(chin.topKinds, [.acne, .breakout])
        XCTAssertEqual(chin.topColours, [.red, .pink])
        let menstrual = try XCTUnwrap(chin.phases.first { $0.phase == .menstrual })
        XCTAssertEqual(menstrual.loggedDays, 6)
        XCTAssertEqual(menstrual.flareDays, 5)
        XCTAssertEqual(menstrual.percent, 83)
        let follicular = try XCTUnwrap(chin.phases.first { $0.phase == .follicular })
        XCTAssertEqual(follicular.percent, 0)
        XCTAssertNil(chin.phases.first { $0.phase == .ovulation }?.percent, "a phase with under 3 logged days has no percentage")
        XCTAssertEqual(chin.phases.map(\.phase), Event.EventType.allCases)
    }

    func testLegacyOtherAcneCountsAsFaceAcne() throws {
        let face = try XCTUnwrap(skinAndSexReport().skin?.areas.first { $0.area == .face })
        XCTAssertEqual(face.loggedDays, 1)
        XCTAssertEqual(face.flareDays, 1)
        XCTAssertEqual(face.topKinds, [.acne])
        XCTAssertEqual(face.topColours, [])
    }

    func testSkinBelowTwoCyclesPrintsCountsOnly() throws {
        let blocks = [tagged(start: date(2026, 8, 10), length: 28, [0: "Skin:Chin/Acne", 1: "Skin:Chin/Acne", 2: "Skin:Chin/Acne",
                                                                    3: "Skin:Chin/Acne"]),
                      block(start: date(2026, 9, 7), length: 28)]
        let r = DoctorReportBuilder.make(events: CycleGenerator.events(startDate: date(2026, 10, 5), cycleLength: 28),
                                         archivedBlocks: blocks, mode: .cycle, today: today)
        let skin = try XCTUnwrap(r.skin)
        XCTAssertEqual(skin.cyclesCovered, 1)
        XCTAssertFalse(skin.hasPhaseData)
        let chin = try XCTUnwrap(skin.areas.first)
        XCTAssertEqual(chin.phases.first?.loggedDays, 4)
        XCTAssertEqual(chin.phases.first?.flareDays, 4)
        XCTAssertTrue(chin.phases.allSatisfy { $0.percent == nil }, "below two cycles no percentage is given")

        let all = try pages(DoctorReportPDFRenderer(today: today).render(r, paper: .a4, name: nil, birthDate: nil))
        XCTAssertEqual(all.count, 2)
        XCTAssertTrue(all[1].contains("Chin"), all[1])
        XCTAssertTrue(all[1].contains("4/4"), all[1])
        XCTAssertFalse(all[1].contains("%"), "counts only: \(all[1])")
    }

    func testSexAndIntercourseOnOneDayCountOncePerCycleAndPhase() throws {
        let sex = try XCTUnwrap(skinAndSexReport().sexualActivity)
        XCTAssertEqual(sex.totalDays, 3, "Intimacy:Sex and Planning:Intercourse on the same day is one day")
        XCTAssertEqual(sex.perPhase.map(\.phase), Event.EventType.allCases)
        XCTAssertEqual(sex.perPhase.map(\.days), [1, 0, 1, 1])
        XCTAssertEqual(sex.perCycle, [
            SexualActivityReport.CycleCount(start: date(2026, 8, 10), days: 1, isCurrent: false),
            SexualActivityReport.CycleCount(start: date(2026, 9, 7), days: 1, isCurrent: false),
            SexualActivityReport.CycleCount(start: date(2026, 10, 5), days: 1, isCurrent: true)
        ])
    }

    func testMenopauseEntriesSupplyNoPhase() throws {
        let entry = Event(eventType: .follicular, date: date(2026, 10, 13), note: "",
                          tags: "Skin:Chin/Acne, Intimacy:Sex", mode: .menopause)
        let cycle = DoctorReportBuilder.make(events: [entry, menstrual(date(2026, 10, 5))], archivedBlocks: [],
                                             mode: .cycle, today: today)
        XCTAssertEqual(cycle.skin?.loggedDays, 0, "Menopause mode entries stay out of the cycle report")
        XCTAssertEqual(cycle.sexualActivity?.totalDays, 0)

        let menopause = DoctorReportBuilder.make(events: [entry], archivedBlocks: [], mode: .menopause, today: today)
        let skin = try XCTUnwrap(menopause.skin)
        XCTAssertEqual(skin.loggedDays, 1)
        XCTAssertTrue(skin.areas[0].phases.allSatisfy { $0.loggedDays == 0 }, "a menopause entry has no phase")
        let sex = try XCTUnwrap(menopause.sexualActivity)
        XCTAssertEqual(sex.totalDays, 1)
        XCTAssertTrue(sex.perPhase.allSatisfy { $0.days == 0 })
        XCTAssertEqual(sex.perCycle, [])
    }

    func testRendererDrawsTheSectionsOnASecondPage() throws {
        let renderer = DoctorReportPDFRenderer(today: today)
        let all = try pages(renderer.render(skinAndSexReport(), paper: .letter, name: "Jane Example", birthDate: nil))
        XCTAssertEqual(all.count, 2)
        XCTAssertTrue(all[0].contains("Average cycle"), "page one keeps the cycle numbers")
        XCTAssertFalse(all[0].contains("Sexual activity"))
        let second = all[1]
        for part in ["Skin", "Chin", "Face", "83% (5/6)", "Acne, breakout", "Red", "Sexual activity", "Menstrual",
                     "Luteal", "Jane Example"] {
            XCTAssertTrue(second.contains(part), "\(part): \(second)")
        }
        XCTAssertTrue(second.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(DoctorReportPDFRenderer.disclaimer),
                      "the disclaimer is the last line of page two: \(second)")
        for word in SkinStats.bannedWords {
            XCTAssertFalse(second.lowercased().contains(word), "no causal wording: \(word)")
        }

        let noSkin = try pages(renderer.render(skinAndSexReport(includeSkin: false), paper: .letter, name: nil, birthDate: nil))
        XCTAssertEqual(noSkin.count, 2)
        XCTAssertFalse(noSkin[1].contains("Chin"), "skin switched off leaves the section out")
        XCTAssertTrue(noSkin[1].contains("Sexual activity"))

        let noSex = try pages(renderer.render(skinAndSexReport(includeSexualActivity: false), paper: .letter, name: nil, birthDate: nil))
        XCTAssertFalse(noSex[1].contains("Sexual activity"))
        XCTAssertTrue(noSex[1].contains("Chin"))

        let neither = try pages(renderer.render(skinAndSexReport(includeSkin: false, includeSexualActivity: false),
                                                paper: .letter, name: nil, birthDate: nil))
        XCTAssertEqual(neither.count, 1, "both off: the report is one page")
        XCTAssertFalse(neither[0].contains("Chin"))
        XCTAssertFalse(neither[0].contains("Sexual activity"))
    }

    func testMenopauseVariantCarriesTheSectionsToo() throws {
        let entry = Event(eventType: .follicular, date: date(2026, 10, 13), note: "",
                          tags: "Skin:Chin/Acne, Intimacy:Sex, Menopause:Hot Flashes", mode: .menopause)
        let r = DoctorReportBuilder.make(events: [entry], archivedBlocks: [], mode: .menopause, today: today)
        let all = try pages(DoctorReportPDFRenderer(today: today).render(r, paper: .a4, name: nil, birthDate: nil))
        XCTAssertEqual(all.count, 2)
        XCTAssertTrue(all[0].contains("Months since last period"))
        XCTAssertTrue(all[1].contains("Chin"))
        XCTAssertTrue(all[1].contains("Sexual activity"))
        XCTAssertFalse(all[1].contains("%"))
    }

    func testSwitchKeysAreDistinct() {
        XCTAssertNotEqual(DoctorReport.includeSkinKey, DoctorReport.includeSexualActivityKey)
    }

    // MARK: - Page

    func testReportHeaderCarriesTheAppIconAsAnImage() throws {
        let data = DoctorReportPDFRenderer().render(report(), paper: .a4, name: nil, birthDate: nil)
        XCTAssertNotNil(data.range(of: Data("/Subtype /Image".utf8)), "the header draws the app icon image")
        XCTAssertEqual(PDFDocument(data: data)?.pageCount, 1)
    }

    func testRendersOnePageWithEmptyStateMessageWhenSparse() throws {
        let r = report(blocks: [block(start: date(2026, 9, 7), length: 28)])
        XCTAssertFalse(r.hasEnoughData)
        let text = try pageText(DoctorReportPDFRenderer().render(r, paper: .letter, name: nil, birthDate: nil))
        XCTAssertTrue(text.contains("Log a few more cycles"), text)
        XCTAssertTrue(text.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("Tracking tool, not medical advice."),
                      "the disclaimer is the last line: \(text)")
    }

    func testFullReportListsStatsSymptomsAndPeriodStartsAndEndsWithDisclaimer() throws {
        let blocks = [block(start: date(2026, 7, 13), length: 28, tags: "Symptom:Cramps"),
                      block(start: date(2026, 8, 10), length: 50),
                      block(start: date(2026, 9, 29), length: 26)]
        let r = report(blocks: blocks)
        let text = try pageText(DoctorReportPDFRenderer().render(r, paper: .letter, name: nil, birthDate: nil))
        XCTAssertTrue(text.contains("Average cycle"), text)
        XCTAssertFalse(text.contains("Average period"), "the app fills in period days, so their number is not hers")
        XCTAssertTrue(text.contains("Last period started"))
        XCTAssertTrue(text.contains("28 to 50 days"))
        XCTAssertTrue(text.contains("Medicines logged"))
        XCTAssertTrue(text.contains("Cramps"))
        XCTAssertTrue(text.contains("Cycle by cycle"))
        XCTAssertTrue(text.contains("50"), "the long cycle's length is on the chart")
        XCTAssertEqual(r.longCycleIndexes, [1])
        XCTAssertNotNil(text.range(of: #"\blong\b"#, options: .regularExpression), "the mark under the bar, not Shortest to longest")
        XCTAssertTrue(text.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("Tracking tool, not medical advice."))
    }

    func testNameAndBirthDateAreNotWrittenToDefaults() throws {
        let name = "Jane Example-Report"
        let birthDate = date(1988, 4, 23)
        let stores: [UserDefaults] = [.standard, AppGroup.defaults]
        let before = stores.map { $0.dictionaryRepresentation() }

        let r = report(blocks: [block(start: date(2026, 8, 10), length: 28), block(start: date(2026, 9, 7), length: 28)])
        let text = try pageText(DoctorReportPDFRenderer().render(r, paper: .letter, name: name, birthDate: birthDate))
        XCTAssertTrue(text.contains(name), "the name is printed on the page")
        XCTAssertTrue(text.contains("1988"), "the birth date is printed on the page")

        for (index, store) in stores.enumerated() {
            let after = store.dictionaryRepresentation()
            XCTAssertEqual(Set(before[index].keys), Set(after.keys), "rendering adds no key to the defaults")
            for (key, value) in after {
                let dump = "\(key) \(value)"
                XCTAssertFalse(dump.contains(name), "the name is never stored (\(key))")
                XCTAssertFalse(dump.contains("1988-04-23"), "the birth date is never stored (\(key))")
            }
        }
    }
}
