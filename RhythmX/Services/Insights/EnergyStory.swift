//  EnergyStory.swift
//  Everything the Your energy sheet says, from her finished cycles only: high and low energy days by phase, how
//  the coming week went in those cycles, what she logged on the same days and how she slept the night before.
//  Medicines, intimacy and typed tags are never named. Pure.

import Foundation

struct EnergyStory: Equatable {
    struct PhaseDays: Equatable, Identifiable {
        let phase: Event.EventType
        let high: Int
        let low: Int

        var id: Event.EventType { phase }
        /// The part of the energy days that were high; nil when none were logged.
        var share: Double? { high + low == 0 ? nil : Double(high) / Double(high + low) }
    }

    struct WeekDay: Equatable, Identifiable {
        let date: Date
        let cycleDay: Int
        /// Cycles with a low, or a high, energy day within a day of this one.
        let lowCycles: Int
        let highCycles: Int
        /// 0 when every cycle was low, 1 when every cycle was high, 0.5 when neither leads.
        let level: Double

        var id: Date { date }

        /// The same in words, for VoiceOver and the largest text sizes.
        var summary: String {
            if lowCycles + highCycles == 0 { return "no energy logged" }
            if lowCycles == highCycles { return "low and high as often" }
            return lowCycles > highCycles ? "more often low" : "more often high"
        }
    }

    struct Companion: Equatable, Identifiable {
        let label: String
        let low: Int
        let high: Int
        var id: String { label }
    }

    /// Average hours asleep before a low and a high day.
    struct Sleep: Equatable {
        let low: Double?
        let high: Double?
    }

    static let maxCompanions = 6
    /// An average of fewer nights says little.
    static let minimumNights = 3

    let cycleCount: Int
    let phases: [PhaseDays]
    /// Seven days from today; empty below `CycleHistory.minimumCycles` and once the period is late.
    let week: [WeekDay]
    let weekLine: String
    /// The line names a day that was low or high in several cycles.
    let weekStandsOut: Bool
    let companions: [Companion]
    let sleep: Sleep?

    var hasEnough: Bool { cycleCount >= CycleHistory.minimumCycles }

    /// - Parameter sleep: hours asleep by the day the night ended on; empty while reading sleep is off.
    static func make(history: CycleHistory, cycleDay: Int, cycleLength: Int, sleep: [Date: TimeInterval], today: Date,
                     calendar: Calendar = .current) -> EnergyStory {
        let phases = Event.EventType.allCases.map {
            PhaseDays(phase: $0, high: history.dayCount(for: EnergyHistory.increased, in: $0),
                      low: history.dayCount(for: EnergyHistory.fatigue, in: $0))
        }
        guard history.hasEnough else {
            return EnergyStory(cycleCount: history.cycles.count, phases: phases, week: [], weekLine: "", weekStandsOut: false, companions: [], sleep: nil)
        }
        let week = week(history: history, cycleDay: cycleDay, cycleLength: cycleLength, today: today, calendar: calendar)
        return EnergyStory(cycleCount: history.cycles.count, phases: phases, week: week.days, weekLine: week.line, weekStandsOut: week.standsOut,
                           companions: companions(history), sleep: nights(history, sleep: sleep, calendar: calendar))
    }

    /// Whether the feeling is already logged that day, under any of its names.
    static func isLogged(_ pick: TagPick, on day: Date, events: [Event], calendar: Calendar = .current) -> Bool {
        let raws = CycleHistory.counted(as: pick)
        return events.contains { calendar.isDate($0.date, inSameDayAs: day) && TagParser.split($0.tags).contains(where: raws.contains) }
    }

    // MARK: - Week ahead

    private static func week(history: CycleHistory, cycleDay: Int, cycleLength: Int, today: Date,
                             calendar: Calendar) -> (days: [WeekDay], line: String, standsOut: Bool) {
        // The day after the last one is the day the period is due, not a late one.
        guard cycleDay <= cycleLength + 1 else {
            return ([], "Your period is later than estimated, so these days cannot be matched to your cycles.", false)
        }
        let low = history.placedDays(for: CycleHistory.counted(as: EnergyHistory.fatigue), inCycleOf: cycleLength)
        let high = history.placedDays(for: CycleHistory.counted(as: EnergyHistory.increased), inCycleOf: cycleLength)
        let count = history.cycles.count
        let days = (0..<7).compactMap { offset -> WeekDay? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today)) else { return nil }
            let day = (cycleDay - 1 + offset) % cycleLength + 1
            let near = (day - 1)...(day + 1)
            let lows = low.filter { !$0.isDisjoint(with: near) }.count
            let highs = high.filter { !$0.isDisjoint(with: near) }.count
            return WeekDay(date: date, cycleDay: day, lowCycles: lows, highCycles: highs,
                           level: 0.5 + 0.5 * Double(highs - lows) / Double(count))
        }
        // The day that stands out most: by cycles around it, then on the day itself, then the soonest.
        var best: (day: WeekDay, isLow: Bool, cycles: Int, exact: Int)?
        for day in days {
            for (isLow, cycles, placed) in [(true, day.lowCycles, low), (false, day.highCycles, high)] {
                let exact = placed.filter { $0.contains(day.cycleDay) }.count
                if (cycles, exact) > (best?.cycles ?? 0, best?.exact ?? 0) { best = (day, isLow, cycles, exact) }
            }
        }
        guard let best else { return (days, "No energy tags around these days in \(history.lastCyclesText).", false) }
        guard best.cycles >= FlowInsights.repeatedCycles else {
            return (days, "None of these days was low or high in more than one of \(history.lastCyclesText).", false)
        }
        let when = calendar.isDate(best.day.date, inSameDayAs: today) ? "today" : "this \(best.day.date.formatted(.dateTime.weekday(.wide)))"
        return (days, "Around day \(best.day.cycleDay), \(when), you logged \(best.isLow ? "low" : "high") energy in "
            + "\(best.cycles == count ? "all" : "\(best.cycles)") of \(history.lastCyclesText).", true)
    }

    // MARK: - Days logged together

    private static func companions(_ history: CycleHistory) -> [Companion] {
        let lowTags = CycleHistory.counted(as: EnergyHistory.fatigue), highTags = CycleHistory.counted(as: EnergyHistory.increased)
        let categories: Set<TagCategory> = [.symptom, .mood, .dietary, .exercise]
        var low: [String: Int] = [:], high: [String: Int] = [:]
        for cycle in history.cycles {
            for entries in Dictionary(grouping: cycle.entries, by: \.day).values {
                let isLow = entries.contains { lowTags.contains($0.raw) }, isHigh = entries.contains { highTags.contains($0.raw) }
                guard isLow || isHigh else { continue }
                let labels = Set(entries.compactMap { entry -> String? in
                    guard !lowTags.contains(entry.raw), !highTags.contains(entry.raw), InsightFacts.isSurfaceable(raw: entry.raw),
                          categories.contains(TagFormLogic.pick(fromRaw: entry.raw).category) else { return nil }
                    if entry.raw == FlowInsights.flowTag { return entry.level == .heavy ? "Heavy flow" : "Flow" }
                    return TagParser.label(for: entry.raw)
                })
                for label in labels {
                    if isLow { low[label, default: 0] += 1 }
                    if isHigh { high[label, default: 0] += 1 }
                }
            }
        }
        let rows = Set(low.keys).union(high.keys).map { Companion(label: $0, low: low[$0] ?? 0, high: high[$0] ?? 0) }
            .filter { $0.low + $0.high >= 2 }
        func strongest(_ rows: [Companion], _ side: KeyPath<Companion, Int>) -> [Companion] {
            rows.sorted { ($1[keyPath: side], $0.label) < ($0[keyPath: side], $1.label) }
        }
        let lows = strongest(rows.filter { $0.low >= $0.high }, \.low), highs = strongest(rows.filter { $0.low < $0.high }, \.high)
        // Half each, and more of one side when the other has fewer.
        let half = maxCompanions / 2
        return Array(lows.prefix(max(half, maxCompanions - highs.count)) + highs.prefix(max(half, maxCompanions - lows.count)))
    }

    // MARK: - Sleep

    private static func nights(_ history: CycleHistory, sleep: [Date: TimeInterval], calendar: Calendar) -> Sleep? {
        func average(_ pick: TagPick) -> Double? {
            let raws = CycleHistory.counted(as: pick)
            let hours = history.cycles.flatMap { cycle in
                Set(cycle.entries.filter { raws.contains($0.raw) }.map(\.day)).compactMap { day -> Double? in
                    calendar.date(byAdding: .day, value: day - 1, to: cycle.start)
                        .flatMap { sleep[calendar.startOfDay(for: $0)] }.flatMap { $0 > 0 ? $0 / 3600 : nil }
                }
            }
            return hours.count >= minimumNights ? hours.reduce(0, +) / Double(hours.count) : nil
        }
        let low = average(EnergyHistory.fatigue), high = average(EnergyHistory.increased)
        return low == nil && high == nil ? nil : Sleep(low: low, high: high)
    }

    /// "6h 05m".
    static func hoursText(_ hours: Double) -> String {
        let minutes = Int((hours * 60).rounded())
        return "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m"
    }
}
