//  CycleHistory.swift
//  Her finished cycles, for the insight sheets and "What your flow says". A finished cycle runs from one logged
//  period start to the next, so a late cycle has its real length even when nothing was logged on the late days.
//  The running cycle is never counted. Pure.

import Foundation

struct CycleHistory: Equatable {
    struct Cycle: Equatable, Identifiable {
        let start: Date
        /// Days from this period start to the next one.
        let length: Int
        /// What was logged in the cycle, oldest first.
        let entries: [Entry]
        /// The days each phase was saved on. A cycle finished in an earlier version has another layout than
        /// `CycleGenerator` gives today.
        var phaseDays: [Event.EventType: ClosedRange<Int>] = [:]

        var id: Date { start }
    }

    /// One tag on one day.
    struct Entry: Equatable {
        let raw: String
        /// 1 is the first day of the period.
        let day: Int
        let phase: Event.EventType
        let level: TagIntensity?
    }

    static let maxCycles = 6
    /// Nothing is said about a pattern before this many finished cycles.
    static let minimumCycles = 3

    /// The last `maxCycles` finished cycles, oldest first.
    let cycles: [Cycle]

    var hasEnough: Bool { cycles.count >= Self.minimumCycles }

    /// - Parameters:
    ///   - events: every live event, `archivedBlocks` every block; Menopause data only marks stretches to skip.
    static func make(events: [Event], archivedBlocks: [ArchivedDataBlock], calendar: Calendar = .current) -> CycleHistory {
        let archived = archivedBlocks.flatMap { block in
            block.groupedEvents.flatMap(\.events).map { (event: $0, isMenopause: block.effectiveMode == .menopause) }
        }
        let all = events.map { (event: $0, isMenopause: false) } + archived
        let isMenopause = { (item: (event: Event, isMenopause: Bool)) in
            item.isMenopause || item.event.effectiveMode == .menopause
        }
        let cycleEvents = all.filter { !isMenopause($0) }.map(\.event)
        let menopauseDays = all.filter(isMenopause).map { calendar.startOfDay(for: $0.event.date) }
        func days(_ from: Date, _ to: Date) -> Int { calendar.dateComponents([.day], from: from, to: to).day ?? 0 }
        let starts = periodStarts(in: cycleEvents, calendar: calendar)

        // Only the cycles that are kept are read, and each day is worked out once: this runs while screens draw.
        let finished = Array(zip(starts, starts.dropFirst()).filter { start, next in
            !isMenopauseStretch(from: start, to: next, menopauseDays: menopauseDays, calendar: calendar)
        }.suffix(maxCycles))
        guard let first = finished.first?.0 else { return CycleHistory(cycles: []) }
        var seen = Set<String>()
        let logged = cycleEvents
            .filter { $0.date >= first && !$0.tags.isEmpty && seen.insert($0.id).inserted }
            .sorted { $0.date < $1.date }
            .map { (event: $0, day: calendar.startOfDay(for: $0.date)) }
        let stored = cycleEvents.filter { $0.date >= first }.map { (type: $0.eventType, day: calendar.startOfDay(for: $0.date)) }
        return CycleHistory(cycles: finished.map { start, next in
            let entries = logged.filter { $0.day >= start && $0.day < next }.flatMap { item in
                TagParser.split(item.event.tags).map {
                    Entry(raw: $0, day: days(start, item.day) + 1, phase: item.event.eventType, level: item.event.intensity(for: $0))
                }
            }
            let length = days(start, next)
            var phaseDays = stored.filter { $0.day >= start && $0.day < next }.reduce(into: [Event.EventType: ClosedRange<Int>]()) {
                let day = days(start, $1.day) + 1
                let range = $0[$1.type] ?? day...day
                $0[$1.type] = min(range.lowerBound, day)...max(range.upperBound, day)
            }
            // Late days with nothing logged are not stored, but the cycle lasted that long.
            if let luteal = phaseDays[.luteal] { phaseDays[.luteal] = luteal.lowerBound...max(luteal.upperBound, length) }
            return Cycle(start: start, length: length, entries: entries, phaseDays: phaseDays)
        })
    }

    /// The period starts that open a cycle. Of two starts too close to be a cycle, the earlier one was logged by
    /// mistake and then logged again, unless every day between them was kept: "Start a new cycle" does that for a
    /// short cycle she confirmed, while a corrected start leaves only tagged days. The Doctor Report uses the same starts.
    static func periodStarts(in cycleEvents: [Event], calendar: Calendar) -> [Date] {
        let keptDays = Set(cycleEvents.map { calendar.startOfDay(for: $0.date) })
        func isConfirmed(_ start: Date, days: Int) -> Bool {
            (0..<days).allSatisfy { offset in
                calendar.date(byAdding: .day, value: offset, to: start).map(keptDays.contains) ?? false
            }
        }
        var starts: [Date] = []
        for start in DoctorReportBuilder.periodStarts(in: cycleEvents, calendar: calendar) {
            if let last = starts.last, let gap = calendar.dateComponents([.day], from: last, to: start).day,
               gap < CyclePredictionService.minimumCycleLength, !isConfirmed(last, days: gap) { starts.removeLast() }
            starts.append(start)
        }
        return starts
    }

    /// A long stretch with Menopause mode entries in it is not a long cycle. A cycle of usual length still counts.
    static func isMenopauseStretch(from start: Date, to next: Date, menopauseDays: [Date], calendar: Calendar) -> Bool {
        (calendar.dateComponents([.day], from: start, to: next).day ?? 0) > FlowInsights.longestUsual
            && menopauseDays.contains { $0 > start && $0 < next }
    }

    // MARK: - What she logged

    /// The tags counted under `pick`: the same feeling logged under another name, retired tags included. Never an
    /// intimacy tag: those stay private.
    static func counted(as pick: TagPick) -> Set<String> {
        let others: [String]
        switch pick.raw {
        case EnergyHistory.fatigue.raw:   others = ["Mood:Tired", "Mood:Low Energy"]
        case EnergyHistory.increased.raw: others = ["Mood:Energetic"]
        case "Symptom:Food Cravings":
            others = (TagLibrary.tags[.dietary] ?? []).filter { $0.hasSuffix("Craving") }.map { "\(TagCategory.dietary.rawValue):\($0)" }
        case "Symptom:Bloating":          others = ["Symptom:Water Retention"]
        case "Symptom:Cramps":            others = ["Symptom:Mild Cramping"]
        default:                          others = []
        }
        return ([pick.raw] + others).reduce(into: Set<String>()) { $0.formUnion(TagLibrary.equivalent($1)) }
    }

    /// For each finished cycle, oldest first: whether `pick` was logged in it, in `phase`.
    func hits(for pick: TagPick, in phase: Event.EventType) -> [Bool] {
        let raws = Self.counted(as: pick)
        return cycles.map { cycle in cycle.entries.contains { $0.phase == phase && raws.contains($0.raw) } }
    }

    /// How many days `pick` was logged on in `phase`, over the finished cycles.
    func dayCount(for pick: TagPick, in phase: Event.EventType) -> Int {
        let raws = Self.counted(as: pick)
        return cycles.reduce(0) { total, cycle in
            total + Set(cycle.entries.filter { $0.phase == phase && raws.contains($0.raw) }.map(\.day)).count
        }
    }

    /// The days `pick` was logged on over the finished cycles, as days of a cycle of `length` days: each keeps
    /// its place within its phase, so cycles of different lengths line up. Sorted, one per day.
    func days(for pick: TagPick, inCycleOf length: Int) -> [Int] {
        placedDays(for: Self.counted(as: pick), inCycleOf: length).reduce(into: Set<Int>()) { $0.formUnion($1) }.sorted()
    }

    /// The same, apart for each finished cycle, oldest first.
    func placedDays(for raws: Set<String>, inCycleOf length: Int) -> [Set<Int>] {
        let target = CycleGenerator.phaseRanges(cycleLength: length)
        return cycles.map { cycle in
            let own = CycleGenerator.phaseRanges(cycleLength: cycle.length)
            var result = Set<Int>()
            for entry in cycle.entries where raws.contains(entry.raw) {
                guard let from = cycle.phaseDays[entry.phase].map({ ($0.lowerBound - 1)..<$0.upperBound })
                        ?? own.first(where: { $0.0 == entry.phase })?.1,
                      let to = target.first(where: { $0.0 == entry.phase })?.1, !to.isEmpty else { continue }
                let place = from.count > 1 ? Double(entry.day - 1 - from.lowerBound) / Double(from.count - 1) : 0
                let offset = (min(max(place, 0), 1) * Double(to.count - 1)).rounded()
                result.insert(to.lowerBound + Int(offset) + 1)
            }
            return result
        }
    }

    /// `picks` with the ones logged in the most cycles, in `phase`, first. Below `minimumCycles` the order stays.
    func ranked(_ picks: [TagPick], in phase: Event.EventType) -> [TagPick] {
        guard hasEnough else { return picks }
        let counts = picks.map { pick in hits(for: pick, in: phase).filter { $0 }.count }
        return picks.indices.sorted { counts[$0] != counts[$1] ? counts[$0] > counts[$1] : $0 < $1 }.map { picks[$0] }
    }

    /// The Possible today headline from her own logs; nil below `minimumCycles` or when none of `picks` came up.
    func possibleLine(_ picks: [TagPick], in phase: Event.EventType) -> String? {
        guard hasEnough, let top = ranked(picks, in: phase).first else { return nil }
        let count = hits(for: top, in: phase).filter { $0 }.count
        guard count > 0 else { return nil }
        return "You logged \(top.value) in this phase in \(count == cycles.count ? "all" : "\(count)") of \(lastCyclesText)."
    }

    /// "your last 4 cycles", "your last cycle".
    var lastCyclesText: String { Self.lastCyclesText(cycles.count) }

    static func lastCyclesText(_ count: Int) -> String { count == 1 ? "your last cycle" : "your last \(count) cycles" }

    /// "2 more finished cycles to go. ", then what will show.
    static func neededLine(finished: Int, then: String) -> String {
        let needed = max(0, minimumCycles - finished)
        return "\(needed) more finished \(needed == 1 ? "cycle" : "cycles") to go. \(then)"
    }
}

/// Your energy: low and high energy days, and the hormone line under them.
enum EnergyHistory {
    static let fatigue = TagPick(category: .symptom, value: "Fatigue")
    static let increased = TagPick(category: .symptom, value: "Increased Energy")
    static let picks = [fatigue, increased]

    /// Low and high energy days in a phase over the finished cycles.
    struct Counts: Codable, Equatable {
        let low: Int
        let high: Int
        let cycles: Int

        var cyclesNeeded: Int { max(0, CycleHistory.minimumCycles - cycles) }

        /// The Your energy headline, from her own logs only.
        var line: String {
            if cyclesNeeded > 0 {
                return "Your energy pattern shows here after \(cyclesNeeded) more finished \(cyclesNeeded == 1 ? "cycle" : "cycles")."
            }
            let parts = [("low", low), ("high", high)].filter { $0.1 > 0 }
                .map { "\($0.0) energy on \($0.1) \($0.1 == 1 ? "day" : "days")" }
            guard !parts.isEmpty else { return "No energy tags logged in this phase over your last \(cycles) cycles." }
            return "You logged \(parts.joined(separator: " and ")) in this phase, over your last \(cycles) cycles."
        }

        /// The same in the few words the tile on Today has room for.
        var shortLine: String {
            if cyclesNeeded > 0 { return "Your pattern shows after \(cyclesNeeded) more \(cyclesNeeded == 1 ? "cycle" : "cycles")." }
            return low + high == 0 ? "None logged in this phase yet." : "Days logged in this phase."
        }
    }

    static func counts(history: CycleHistory, phase: Event.EventType) -> Counts {
        Counts(low: history.dayCount(for: fatigue, in: phase), high: history.dayCount(for: increased, in: phase),
               cycles: history.cycles.count)
    }

    /// The tag that suits the phase first.
    static func picks(for phase: Event.EventType?) -> [TagPick] {
        switch phase {
        case .follicular?, .ovulation?: return [increased, fatigue]
        default:                        return picks
        }
    }

    /// What hormones usually do in the phase. Never a claim about her own energy. Checked 2026-12-24 against
    /// Cleveland Clinic (10132-menstrual-cycle), Office on Women's Health (your-menstrual-cycle) and PMC6710244.
    static func hormoneLine(for phase: Event.EventType) -> String {
        let hormones: String
        switch phase {
        case .menstrual:  hormones = "Estrogen and progesterone are usually low at the start of a period."
        case .follicular: hormones = "Estrogen usually rises in the days before ovulation."
        case .ovulation:  hormones = "LH usually surges just before ovulation."
        case .luteal:     hormones = "Progesterone usually rises after ovulation, then falls before a period."
        }
        return hormones
    }
}
