//  CycleHistory.swift
//  Her finished cycles, for "In your cycles" and "What your flow says". A finished cycle runs from one logged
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
    /// "In your cycles" says nothing about a pattern before this many finished cycles.
    static let minimumCycles = 3

    /// The last `maxCycles` finished cycles, oldest first.
    let cycles: [Cycle]

    var hasEnough: Bool { cycles.count >= Self.minimumCycles }
    var cyclesNeeded: Int { max(0, Self.minimumCycles - cycles.count) }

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

        // Two starts too close to be a cycle: the earlier one was logged by mistake and then logged again.
        var starts: [Date] = []
        for start in DoctorReportBuilder.periodStarts(in: cycleEvents, calendar: calendar) {
            if let last = starts.last, days(last, start) < CyclePredictionService.minimumCycleLength { starts.removeLast() }
            starts.append(start)
        }

        var seen = Set<String>()
        let unique = cycleEvents.filter { seen.insert($0.id).inserted }.sorted { $0.date < $1.date }
        let finished: [Cycle] = zip(starts, starts.dropFirst()).compactMap { start, next in
            // A stretch tracked in Menopause mode is not a long cycle.
            guard !menopauseDays.contains(where: { $0 > start && $0 < next }) else { return nil }
            let entries = unique.flatMap { event -> [Entry] in
                let day = calendar.startOfDay(for: event.date)
                guard day >= start, day < next else { return [] }
                return TagParser.split(event.tags).map {
                    Entry(raw: $0, day: days(start, day) + 1, phase: event.eventType, level: event.intensity(for: $0))
                }
            }
            return Cycle(start: start, length: days(start, next), entries: entries)
        }
        return CycleHistory(cycles: Array(finished.suffix(maxCycles)))
    }

    // MARK: - In your cycles

    /// For each finished cycle, oldest first: whether `pick` was logged in it, in `phase`.
    func hits(for pick: TagPick, in phase: Event.EventType) -> [Bool] {
        let raws = TagLibrary.equivalent(pick.raw)
        return cycles.map { cycle in cycle.entries.contains { $0.phase == phase && raws.contains($0.raw) } }
    }

    /// How many days `pick` was logged on in `phase`, over the finished cycles.
    func dayCount(for pick: TagPick, in phase: Event.EventType) -> Int {
        let raws = TagLibrary.equivalent(pick.raw)
        return cycles.reduce(0) { total, cycle in
            total + Set(cycle.entries.filter { $0.phase == phase && raws.contains($0.raw) }.map(\.day)).count
        }
    }

    /// "your last 4 cycles", "your last cycle".
    var lastCyclesText: String { cycles.count == 1 ? "your last cycle" : "your last \(cycles.count) cycles" }

    static func hitsText(_ hits: [Bool]) -> String {
        let count = hits.filter { $0 }.count
        return hits.count == 1 ? "\(count) of your last cycle" : "\(count) of your last \(hits.count) cycles"
    }
}

/// "In your cycles" on the Your energy sheet: the two tags it counts and the hormone line under them.
enum EnergyHistory {
    static let fatigue = TagPick(category: .symptom, value: "Fatigue")
    static let increased = TagPick(category: .symptom, value: "Increased Energy")
    static let picks = [fatigue, increased]

    /// The tag that suits the phase first.
    static func picks(for phase: Event.EventType?) -> [TagPick] {
        switch phase {
        case .follicular?, .ovulation?: return [increased, fatigue]
        default:                        return picks
        }
    }

    /// What hormones usually do in the phase. Never a claim about her own energy.
    static func hormoneLine(for phase: Event.EventType) -> String {
        let hormones: String
        switch phase {
        case .menstrual:  hormones = "Estrogen and progesterone are usually low at the start of a period."
        case .follicular: hormones = "Estrogen usually rises in the days before ovulation."
        case .ovulation:  hormones = "LH and estrogen usually peak around ovulation."
        case .luteal:     hormones = "Progesterone usually rises after ovulation, then falls before a period."
        }
        return hormones + " Some people notice a change in energy. Others do not."
    }
}
