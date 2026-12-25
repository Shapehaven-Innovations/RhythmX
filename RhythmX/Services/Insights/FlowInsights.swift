//  FlowInsights.swift
//  "What your flow says": plain facts from her own logs over her finished cycles, and which of the five guide
//  topics (`FlowGuideContent`) those facts make worth reading. It never says how long a period lasted, because
//  the app fills in period days itself, and it never names a cause. Pure.

import Foundation

struct FlowInsights: Equatable {
    enum Topic: String, CaseIterable, Identifiable {
        case heavy, light, long, short, irregular
        var id: String { rawValue }
    }

    struct Cycle: Equatable, Identifiable {
        let start: Date
        let length: Int
        let heavyDays: Int
        let lightDays: Int
        /// Light was marked and no other flow was logged.
        let isLightOnly: Bool

        var id: Date { start }
    }

    static let flowTag = "Symptom:Flow"
    static let birthControlTag = "Medication:Birth Control"
    /// Flow is read on these first days of a cycle; a later Flow tag is not that period.
    static let flowDays = 1...10

    // Adult ranges: FIGO 2018, and 90 days from the 2023 PCOS guideline.
    static let longestUsual = 38
    static let shortestUsual = 24
    static let longGap = 90
    static let widestUsualRange = 9
    /// One unusual cycle says little; a topic needs at least this many.
    static let repeatedCycles = 2
    static let minimumForRange = 3
    /// One heavy day in a period is common, so a cycle needs this many before Heavy is worth a look. The owner's
    /// choice (2026-12-24), not a medical limit: heavy is judged by the person.
    static let repeatedHeavyDays = 2

    /// The last finished cycles, oldest first (`CycleHistory`).
    let cycles: [Cycle]
    /// Birth control was logged in these cycles or since: the usual ranges for length and light flow do not
    /// apply, so neither is highlighted.
    let rangesDoNotApply: Bool

    static func make(history: CycleHistory, events: [Event]) -> FlowInsights {
        let cycles = history.cycles.map { cycle -> Cycle in
            var levels: [Int: [TagIntensity?]] = [:]
            for entry in cycle.entries where entry.raw == flowTag && flowDays.contains(entry.day) {
                levels[entry.day, default: []].append(entry.level)
            }
            // The highest level of a day counts, as in Apple Health.
            let perDay = levels.values.map { day in day.compactMap { $0 }.max() }
            let heavy = perDay.filter { $0 == .heavy }.count
            let light = perDay.filter { $0 == .light }.count
            return Cycle(start: cycle.start, length: cycle.length, heavyDays: heavy, lightDays: light,
                         isLightOnly: light > 0 && light == perDay.count)
        }
        let inHistory = history.cycles.contains { $0.entries.contains { $0.raw == birthControlTag } }
        let live = events.contains { TagParser.split($0.tags).contains(birthControlTag) }
        return FlowInsights(cycles: cycles, rangesDoNotApply: inHistory || live)
    }

    static func make(events: [Event], archivedBlocks: [ArchivedDataBlock], calendar: Calendar = .current) -> FlowInsights {
        make(history: CycleHistory.make(events: events, archivedBlocks: archivedBlocks, calendar: calendar), events: events)
    }

    // MARK: - Facts

    var heavyCycles: Int { cycles.filter { $0.heavyDays > 0 }.count }
    var lightCycles: Int { cycles.filter { $0.lightDays > 0 }.count }
    var heavyDays: Int { cycles.reduce(0) { $0 + $1.heavyDays } }
    var lightDays: Int { cycles.reduce(0) { $0 + $1.lightDays } }
    var shortest: Int? { cycles.map(\.length).min() }
    var longest: Int? { cycles.map(\.length).max() }
    /// A gap this long may only mean that a period was not logged.
    var mayHaveSkippedLogging: Bool { cycles.contains { $0.length > Self.longGap } }

    private var longGaps: Int { cycles.filter { $0.length > Self.longGap }.count }

    /// Shortest to longest, leaving out gaps that may only be missed logging.
    var range: Int? {
        let lengths = cycles.map(\.length).filter { $0 <= Self.longGap }
        guard lengths.count >= Self.minimumForRange, let low = lengths.min(), let high = lengths.max() else { return nil }
        return high - low
    }

    /// The topics her logs point to, in guide order.
    var worthALook: [Topic] {
        Topic.allCases.filter { topic in
            switch topic {
            case .heavy:
                return cycles.filter { $0.heavyDays >= Self.repeatedHeavyDays }.count >= Self.repeatedCycles
            case .light:
                return !rangesDoNotApply && cycles.filter(\.isLightOnly).count >= Self.repeatedCycles
            case .long:
                return !rangesDoNotApply
                    && (mayHaveSkippedLogging || cycles.filter { $0.length > Self.longestUsual }.count >= Self.repeatedCycles)
            case .short:
                return !rangesDoNotApply && cycles.filter { $0.length < Self.shortestUsual }.count >= Self.repeatedCycles
            case .irregular:
                return !rangesDoNotApply && (range ?? 0) > Self.widestUsualRange
            }
        }
    }

    /// Enough to show facts: the usual number of cycles, or something already worth a look.
    var hasEnough: Bool { cycles.count >= CycleHistory.minimumCycles || !worthALook.isEmpty }

    // MARK: - Sentences

    private var lastCycles: String { cycles.count == 1 ? "your last cycle" : "your last \(cycles.count) cycles" }

    /// One sentence for a topic, only from her logs.
    func sentence(for topic: Topic) -> String {
        switch topic {
        case .heavy: return "You marked Heavy in \(heavyCycles) of \(lastCycles)."
        case .light: return "You marked only Light in \(cycles.filter(\.isLightOnly).count) of \(lastCycles)."
        case .long:
            let long = cycles.filter { $0.length > Self.longestUsual && $0.length <= Self.longGap }.count
            let gap = (longGaps == 1 ? "One gap" : "\(longGaps) gaps") + " between periods "
                + (longGaps == 1 ? "was" : "were") + " over \(Self.longGap) days."
            if mayHaveSkippedLogging, long < Self.repeatedCycles { return gap + " Ignore this if you skipped logging." }
            let repeated = "\(long) of \(lastCycles) were over \(Self.longestUsual) days."
            return mayHaveSkippedLogging ? "\(repeated) \(gap) That part may only be skipped logging." : repeated
        case .short: return "\(cycles.filter { $0.length < Self.shortestUsual }.count) of \(lastCycles) were under \(Self.shortestUsual) days."
        case .irregular: return (mayHaveSkippedLogging ? "Without the long gap, your" : "Your") + " shortest and longest cycles were \(range ?? 0) days apart."
        }
    }

    /// The line on the cards: what stands out, or the plain facts when nothing does.
    var summary: String {
        guard hasEnough else { return "Not enough to go on yet. Mark Light or Heavy when you log Flow." }
        if let first = worthALook.first { return sentence(for: first) }
        // Still a plain fact, without the badge.
        if heavyCycles >= Self.repeatedCycles { return sentence(for: .heavy) }
        return "\(lengthText) from one period start to the next."
    }

    /// The fuller card's text: up to two topics.
    var longSummary: String {
        guard hasEnough, !worthALook.isEmpty else { return summary }
        return worthALook.prefix(2).map(sentence(for:)).joined(separator: " ")
    }

    /// "24 to 34 days", or "28 days" when every cycle was the same.
    var lengthText: String {
        guard let shortest, let longest else { return "" }
        return shortest == longest ? "\(shortest) days" : "\(shortest) to \(longest) days"
    }

    /// "Heavy on 2 days, Light on 1 day"; nil when neither was marked.
    static func flowText(_ cycle: Cycle) -> String? {
        func on(_ count: Int) -> String { count == 1 ? "on 1 day" : "on \(count) days" }
        let parts = [cycle.heavyDays > 0 ? "Heavy \(on(cycle.heavyDays))" : nil,
                     cycle.lightDays > 0 ? "Light \(on(cycle.lightDays))" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}
