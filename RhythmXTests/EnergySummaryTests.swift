import XCTest
@testable import RhythmX

final class EnergySummaryTests: XCTestCase {
    private typealias Tag = CycleFixture.Tag
    private let calendar = Calendar.current
    private let today = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 9))!   // a Friday
    private let low = EnergyHistory.fatigue.raw
    private let high = EnergyHistory.increased.raw

    private func summary(cycles: Int = 3, tags: [Tag], phase: Event.EventType = .luteal, slept: Double? = nil) -> EnergySummary {
        let start = calendar.date(byAdding: .day, value: -21, to: calendar.startOfDay(for: today))!
        let made = CycleFixture.make(Array(repeating: 28, count: cycles), runningStart: start, tags: tags)
        let history = CycleHistory.make(events: made.events, archivedBlocks: made.blocks)
        var sleep: [Date: TimeInterval] = [:]
        if let slept {
            for event in made.blocks.flatMap({ $0.groupedEvents.flatMap(\.events) }) { sleep[calendar.startOfDay(for: event.date)] = slept * 3600 }
        }
        return EnergySummary.make(story: EnergyStory.make(history: history, cycleDay: 22, cycleLength: 28, sleep: sleep, today: today), phase: phase)
    }

    private var tags: [Tag] {
        (0..<3).flatMap { [Tag(cycle: $0, day: 26, raw: low), Tag(cycle: $0, day: 26, raw: "Symptom:Cramps"),
                           Tag(cycle: $0, day: 9, raw: high), Tag(cycle: $0, day: 9, raw: "Exercise:Run")] }
    }

    private func answer(_ topic: EnergySummary.Topic, in summary: EnergySummary) throws -> [String] {
        try XCTUnwrap(summary.answer(topic)).facts
    }

    func testEachTopicSaysOnlyWhatWasLogged() throws {
        let made = summary(tags: tags, slept: 6.5)
        XCTAssertEqual(try answer(.overview, in: made), [
            "3 of your 3 low energy days were in your luteal phase.", "3 of your 3 high energy days were in your follicular phase.",
            "Around day 26, this Tuesday, you logged low energy in all of your last 3 cycles.",
        ])
        XCTAssertEqual(try answer(.phase, in: made), ["You logged low energy on 3 days in your luteal phase over your last 3 cycles."])
        XCTAssertEqual(try answer(.low, in: made), ["You logged Cramps on 3 low energy days.", "You slept 6h 30m on average before low energy days."])
        XCTAssertEqual(try answer(.high, in: made), ["You logged Run on 3 high energy days.", "You slept 6h 30m on average before high energy days."])
        XCTAssertEqual(try answer(.week, in: made).count, 1)
    }

    func testNothingIsOfferedWithoutEnoughToGoOn() {
        XCTAssertTrue(summary(cycles: 2, tags: tags).answers.isEmpty)
        XCTAssertEqual(summary(tags: []).answers.map(\.topic), [.week], "the week line still says nothing was logged")
    }

    func testHeavyFlowMayBeNamed() throws {
        let made = summary(tags: (0..<3).flatMap { [Tag(cycle: $0, day: 2, raw: low), Tag(cycle: $0, day: 2, raw: FlowInsights.flowTag, level: .heavy)] })
        let answer = try XCTUnwrap(made.answer(.low))
        XCTAssertEqual(answer.facts, ["You logged Heavy flow on 3 low energy days."])
        XCTAssertTrue(EnergySummaryWriter.isBacked(answer.plainText, by: answer, labels: made.labels))
    }

    func testAPeriodReadsAsAPeriod() throws {
        XCTAssertEqual(try answer(.phase, in: summary(tags: [Tag(cycle: 0, day: 2, raw: low)], phase: .menstrual)),
                       ["You logged low energy on 1 day during your period over your last 3 cycles."])
    }

    func testWordingThatKeepsTheFactsPasses() throws {
        let made = summary(tags: tags, slept: 6.5)
        let low = try XCTUnwrap(made.answer(.low))
        XCTAssertTrue(EnergySummaryWriter.isBacked(low.plainText, by: low, labels: made.labels))
        XCTAssertTrue(EnergySummaryWriter.isBacked("Cramps came up on 3 of the low energy days. You slept about 6h 30m on average before low energy days.",
                                                   by: low, labels: made.labels))
        for answer in made.answers {
            XCTAssertTrue(EnergySummaryWriter.isBacked(answer.plainText, by: answer, labels: made.labels), answer.plainText)
        }
    }

    func testWordingThatChangesAFactFails() throws {
        let made = summary(tags: tags, slept: 6.5)
        let low = try XCTUnwrap(made.answer(.low)), overview = try XCTUnwrap(made.answer(.overview))
        for text in [
            "You logged Cramps on 3 high energy days. You slept 6h 30m on average before low energy days.",
            "You logged Cramps on 6 low energy days. You slept 30h 3m on average before low energy days.",
            "You logged Cramps on 3 low energy days because you slept badly. You slept 6h 30m on average before low energy days.",
            "You logged Run on 3 low energy days. You slept 6h 30m on average before low energy days.",
            "You logged Cramps on 3 low energy days.",
            "Cramps gave you 3 low energy days. You slept 6h 30m on average before low energy days.",
            "Cramps brought on 3 low energy days. You slept 6h 30m on average before low energy days.",
            "You didn't log Cramps on 3 low energy days. You slept 6h 30m on average before low energy days.",
            "You didn\u{2019}t log Cramps on 3 low energy days. You slept 6h 30m on average before low energy days.",
            "You logged Cramps on 3 low energy days. You slept 6h 30m before low energy days.",
            "You logged Cramps on 3 low energy days. You slept 6h 30m on average before low energy days. You should rest.",
            "",
        ] { XCTAssertFalse(EnergySummaryWriter.isBacked(text, by: low, labels: made.labels), text) }
        XCTAssertFalse(EnergySummaryWriter.isBacked(overview.plainText.replacingOccurrences(of: "Tuesday", with: "Monday"), by: overview, labels: made.labels))
        XCTAssertFalse(EnergySummaryWriter.isBacked(overview.plainText.replacingOccurrences(of: "cycles", with: "months"), by: overview, labels: made.labels))
        XCTAssertFalse(EnergySummaryWriter.isBacked(overview.plainText.replacingOccurrences(of: "luteal", with: "follicular"), by: overview, labels: made.labels))
    }

    func testNumbersKeepTheirMeaning() {
        let answer = EnergySummary.Answer(topic: .overview, facts: ["3 of your 5 low energy days were in your luteal phase."])
        XCTAssertTrue(EnergySummaryWriter.isBacked("You had 3 of your 5 low energy days in the luteal phase.", by: answer, labels: []))
        for text in ["3 of your 5 luteal phase days had low energy.", "You logged low energy on 3 of your last 5 luteal phase days.",
                     "5 of your 3 low energy days were in your luteal phase."] {
            XCTAssertFalse(EnergySummaryWriter.isBacked(text, by: answer, labels: []), text)
        }
    }

    func testTheWriterFallsBackToThePlainSentences() async throws {
        let made = summary(tags: tags)
        let answer = try XCTUnwrap(made.answer(.high))
        var asked = 0
        let good = await EnergySummaryWriter(availability: { true }, generate: { _, prompt in
            asked += 1
            XCTAssertEqual(prompt, "Facts:\n- You logged Run on 3 high energy days.")
            return " You noted Run on 3 high energy days.\n"
        }).text(for: answer, labels: made.labels)
        XCTAssertEqual(good, "You noted Run on 3 high energy days.")
        let wrong = await EnergySummaryWriter(availability: { true }, generate: { _, _ in "Run gives you high energy." }).text(for: answer, labels: made.labels)
        XCTAssertNil(wrong)
        let failed = await EnergySummaryWriter(availability: { true }, generate: { _, _ in throw InsightGenerationError.unavailable }).text(for: answer, labels: made.labels)
        XCTAssertNil(failed)
        let off = await EnergySummaryWriter(availability: { false }, generate: { _, _ in asked += 1; return "" }).text(for: answer, labels: made.labels)
        XCTAssertNil(off)
        XCTAssertEqual(asked, 1, "the model is not asked while it is unavailable")
    }
}
