import XCTest
@testable import RhythmX

final class PeriodSignTests: XCTestCase {
    private func cycle(_ length: Int, heavy: Int = 0, lightOnly: Bool = false) -> FlowInsights.Cycle {
        FlowInsights.Cycle(start: Date(timeIntervalSince1970: Double(length) * 86_400), length: length, heavyDays: heavy,
                           lightDays: lightOnly ? 1 : 0, isLightOnly: lightOnly)
    }
    private func lines(_ cycles: [FlowInsights.Cycle], birthControl: Bool = false) -> [String?] {
        let insights = FlowInsights(cycles: cycles, rangesDoNotApply: birthControl)
        return PeriodSign.allCases.map { $0.yourLine(insights) }
    }

    func testTheSixSignsInTheOrderOfTheDrawing() {
        XCTAssertEqual(PeriodSign.allCases.map(\.title), ["Early", "Late", "Painful", "Heavy", "Spotting", "Light"])
        for sign in PeriodSign.allCases {
            XCTAssertFalse(sign.reasons.isEmpty)
            for banned in ["you have ", "blood", "\u{2014}", "\u{2013}"] { XCTAssertFalse(sign.reasons.localizedCaseInsensitiveContains(banned)) }
        }
    }

    func testHerCountsComeFromHerFinishedCyclesOnly() {
        XCTAssertEqual(lines([cycle(22), cycle(40), cycle(28, heavy: 1), cycle(28, lightOnly: true)]),
                       ["You: 1 of your last 4", "You: 1 of your last 4", nil, "You: 1 of your last 4", nil, "You: 1 of your last 4"])
        XCTAssertEqual(lines([cycle(28), cycle(28), cycle(28)]), [nil, nil, nil, nil, nil, nil])
        XCTAssertEqual(lines([cycle(22), cycle(22)]), [nil, nil, nil, nil, nil, nil], "too few cycles")
    }

    func testBirthControlAndALongGapHoldBackTheLengthCounts() {
        XCTAssertEqual(lines([cycle(22), cycle(40), cycle(28, heavy: 1, lightOnly: true)], birthControl: true),
                       [nil, nil, nil, "You: 1 of your last 3", nil, nil])
        XCTAssertNil(lines([cycle(120), cycle(28), cycle(28)])[1], "a gap this long may only be skipped logging")
    }
}
