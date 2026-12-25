import XCTest
@testable import RhythmX

final class PhaseNowTests: XCTestCase {
    private let today = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 9))!

    private func cards(_ lengths: [Int], day: Int, tags: [CycleFixture.Tag] = []) -> [PhaseNow.Card] {
        let start = Calendar.current.date(byAdding: .day, value: 1 - day, to: Calendar.current.startOfDay(for: today))!
        let made = CycleFixture.make(lengths, runningStart: start, tags: tags)
        let history = CycleHistory.make(events: made.events, archivedBlocks: made.blocks)
        let snapshot = PhaseWidgetSnapshot.make(events: made.events, archived: made.blocks, today: today)
        return PhaseNow.cards(history: history, overview: CycleOverview.make(history: history, events: made.events, snapshot: snapshot,
                                                                             mode: .cycle, today: today))
    }

    func testThreeCardsInTheOrderOfTheDrawing() {
        let mood = (0..<3).map { CycleFixture.Tag(cycle: $0, day: 23, raw: "Mood:Mood Swings") }
        let cards = cards([28, 28, 28, 28], day: 26, tags: mood)
        XCTAssertEqual(cards.map(\.eyebrow), ["In your body", "In your logs", "Coming up"])
        XCTAssertEqual(cards[0].text, "Progesterone is usually falling now. When it is low, a period starts.")
        XCTAssertEqual(cards[0].link, "What is progesterone?")
        XCTAssertEqual(cards[0].destination, .hormone(.progesterone))
        XCTAssertEqual(cards[1].text, "You logged Mood Swings in this phase in 3 of your last 4 cycles.")
        XCTAssertEqual(cards[1].link, "See your cycles")
        XCTAssertEqual(cards[2].text, "Period may start around Dec 28.")
    }

    func testBelowThreeCyclesHerLogsSayHowManyMore() {
        XCTAssertEqual(cards([28], day: 26)[1].text, "2 more finished cycles to go. Then your own pattern shows here.")
        XCTAssertEqual(cards([28, 28, 28], day: 26)[1].text, "No common symptom of this phase in your last 3 cycles.")
    }

    func testIntimacyIsNeverNamed() {
        let tags = (0..<3).map { CycleFixture.Tag(cycle: $0, day: 9, raw: "Intimacy:High Libido") }
        XCTAssertFalse(cards([28, 28, 28], day: 9, tags: tags)[1].text.contains("Libido"))
    }

    func testEveryDayOfAnyCycleHasAHormoneLine() {
        for length in [20, 28, 45] {
            for day in 1...length {
                let line = PhaseNow.body(day: day, length: length)
                XCTAssertTrue(line.text.contains("usually"), line.text)
                XCTAssertFalse(line.text.contains("\u{2014}"))
            }
        }
        XCTAssertEqual(PhaseNow.body(day: 14, length: 28).hormone, .lh)
        XCTAssertEqual(PhaseNow.body(day: 31, length: 28).hormone, .progesterone)
    }

    func testNoCycleMeansNoCards() {
        XCTAssertTrue(PhaseNow.cards(history: CycleHistory(cycles: []), overview: nil).isEmpty)
    }
}
