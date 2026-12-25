//  CycleForecast.swift
//  The next expected periods, how far each could shift, and their
//  estimated fertile windows. Worked out on the fly, never stored. Pure.
//  Method and constants: docs/research/cycle-forecast-research.md, section 2.

import Foundation

struct CycleForecast: Equatable {
    struct Period: Equatable {
        let start: Date
        let days: Int
        /// Days the period could start earlier or later.
        let spread: Int
        /// The window of the cycle that starts with this period.
        let fertile: ClosedRange<Date>?
        /// Days that window could be earlier or later.
        let fertileSpread: Int
    }

    enum Mark { case period, fertile, shift }

    let periods: [Period]
    let isTooVariable: Bool
    /// Start of today: nothing before it is forecast.
    let today: Date

    private static let count = 3
    private static let lengthRange = 20...45
    private static let fertileLengths = 21...40
    /// Aims at 8 in 10 periods starting inside the spread.
    private static let quantile = 1.28
    /// How much one person's cycles usually differ, for one or two finished cycles.
    private static let typicalDeviation = 2.6
    private static let spreadRange = 1...7
    /// Longest minus shortest above this is too variable to look further ahead.
    private static let regularRange = 9
    /// How much the days from ovulation to the next period differ.
    private static let lutealSpread = 2

    /// Nil without a running cycle or a finished one. `chosenLength`: the running cycle's length, when she
    /// set it herself; without a finished cycle it is her usual one.
    static func make(events: [Event], archivedBlocks: [ArchivedDataBlock], today: Date, calendar: Calendar = .current,
                     chosenLength: Int? = nil) -> CycleForecast? {
        let events = events.filter { $0.effectiveMode != .menopause }
        let blocks = archivedBlocks.filter(\.isCycle)
        guard let first = CyclePredictionService.nextPeriodStart(events: events, archivedBlocks: blocks, calendar: calendar) else { return nil }
        let today = calendar.startOfDay(for: today)
        let lengths = CycleLength.usable(CycleLength.finished(events: events, blocks: blocks, calendar: calendar))
        let length = min(max(CycleLength.expected(lengths) ?? chosenLength ?? 28, lengthRange.lowerBound), lengthRange.upperBound)
        let isTooVariable = tooVariable(lengths)
        let isLate = first < today
        let hasWindow = !isTooVariable && !isLate && fertileLengths.contains(length)
        let days = periodDays(events: events, blocks: blocks, calendar: calendar)

        func date(_ offset: Int, from start: Date) -> Date { calendar.date(byAdding: .day, value: offset, to: start) ?? start }
        let periods = (1...(isTooVariable || isLate ? 1 : count)).map { number in
            let start = date((number - 1) * length, from: first)
            let ovulation = CycleGenerator.ovulationDay(cycleLength: length) - 1
            return Period(start: start, days: days,
                          spread: isTooVariable ? spreadRange.upperBound : spread(number, lengths: lengths, isGiven: chosenLength != nil),
                          fertile: hasWindow ? date(ovulation - 6, from: start)...date(ovulation + 1, from: start) : nil,
                          fertileSpread: spread(number + 1, lengths: lengths, isGiven: chosenLength != nil) + lutealSpread)
        }
        return CycleForecast(periods: periods, isTooVariable: isTooVariable, today: today)
    }

    /// Whether the running cycle's fertile window is too uncertain to show: cycles that vary too much, or a length
    /// outside 21 to 40 days. An ovulation test that places it shows it whatever the lengths.
    static func hidesRunningWindow(events: [Event], archivedBlocks: [ArchivedDataBlock], calendar: Calendar = .current) -> Bool {
        guard let running = RunningCycleEstimate.layout(of: events, calendar: calendar) else { return false }
        if let test = RunningCycleEstimate.testOffset(in: events, calendar: calendar),
           RunningCycleEstimate.ovulationDay(in: events, calendar: calendar) == test + 2 { return false }
        let lengths = CycleLength.usable(CycleLength.finished(events: events, blocks: archivedBlocks, calendar: calendar))
        return !fertileLengths.contains(running.length) || tooVariable(lengths)
    }

    /// What to draw on `date`: likely period days first, then fertile days, then the days a period could shift to.
    func mark(on date: Date, calendar: Calendar = .current) -> Mark? {
        let day = calendar.startOfDay(for: date)
        guard day >= today else { return nil }
        let offsets = periods.map { (period: $0, offset: calendar.dateComponents([.day], from: $0.start, to: day).day ?? .max) }
        if offsets.contains(where: { (0..<$0.period.days).contains($0.offset) }) { return .period }
        if periods.contains(where: { $0.fertile?.contains(day) == true }) { return .fertile }
        if offsets.contains(where: { (-$0.period.spread..<($0.period.days + $0.period.spread)).contains($0.offset) }) { return .shift }
        return nil
    }

    /// The day panel's line for `date`.
    func line(for date: Date, calendar: Calendar = .current) -> String? {
        switch mark(on: date, calendar: calendar) {
        case .period: return "Period likely"
        case .shift:
            let day = calendar.startOfDay(for: date)
            let isBefore = periods.contains { period in
                (-period.spread..<0).contains(calendar.dateComponents([.day], from: period.start, to: day).day ?? 0)
            }
            return isBefore ? "Period could start" : "Period could run this late"
        case .fertile:
            let day = calendar.startOfDay(for: date)
            let days = periods.first { $0.fertile?.contains(day) == true }?.fertileSpread ?? 0
            return "Estimated fertile window. Could be earlier or later by about \(days) days."
        case nil: return nil
        }
    }

    /// Shown under the month.
    var note: String? { isTooVariable ? "Your cycles vary, so later dates are hard to estimate." : nil }

    private static func deviation(_ lengths: [Int]) -> Double {
        guard lengths.count >= CycleLength.enough else { return typicalDeviation }
        let mean = Double(lengths.reduce(0, +)) / Double(lengths.count)
        let squares = lengths.reduce(0) { $0 + pow(Double($1) - mean, 2) }
        return max((squares / Double(lengths.count - 1)).squareRoot(), 1)
    }

    private static func rawSpread(_ number: Int, lengths: [Int]) -> Double {
        quantile * deviation(lengths) * (Double(number) + 1 / Double(lengths.count)).squareRoot()
    }

    private static func spread(_ number: Int, lengths: [Int], isGiven: Bool) -> Int {
        guard !lengths.isEmpty else { return isGiven && number == 1 ? 5 : spreadRange.upperBound }
        return min(max(Int(rawSpread(number, lengths: lengths).rounded()), spreadRange.lowerBound), spreadRange.upperBound)
    }

    private static func tooVariable(_ lengths: [Int]) -> Bool {
        guard lengths.count >= CycleLength.enough, let longest = lengths.max(), let shortest = lengths.min() else { return false }
        return longest - shortest > regularRange || rawSpread(1, lengths: lengths) > Double(spreadRange.upperBound)
    }

    /// The median of her period lengths, 2 to 8 days; 5 when unknown.
    private static func periodDays(events: [Event], blocks: [ArchivedDataBlock], calendar: Calendar) -> Int {
        let counts = (blocks.map { $0.groupedEvents.flatMap(\.events) } + [events])
            .map { cycle in Set(cycle.filter { $0.eventType == .menstrual }.map { calendar.startOfDay(for: $0.date) }).count }
            .filter { $0 > 0 }.sorted()
        guard !counts.isEmpty else { return 5 }
        let middle = counts.count / 2
        let median = counts.count.isMultiple(of: 2) ? (counts[middle - 1] + counts[middle] + 1) / 2 : counts[middle]
        return min(max(median, 2), 8)
    }
}
