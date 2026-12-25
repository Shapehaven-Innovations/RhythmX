//  CycleLength.swift
//  Compiled into the app and the widget extension. How long her cycles are, and the one usual length every
//  screen, reminder and new cycle starts from. Pure.

import Foundation

enum CycleLength {
    /// Longer than this is not one cycle: a period went unlogged.
    static let longest = 90
    static let newest = 6
    /// With fewer finished cycles than this, one long gap cannot be told from an unlogged period.
    static let enough = 3
    /// The longest length Log Period offers (`PeriodStartPlan.cycleLengthRange`).
    static let longestFromFew = 45
    /// The length one or two cycles are averaged with.
    static let typical = 29

    /// Days from each finished cycle's period start to the next one, oldest first, so a late cycle has its real
    /// length even when nothing was logged on the late days. With no running cycle the newest one has no next
    /// start and counts its stored days.
    static func finished(events: [Event], blocks: [ArchivedDataBlock], calendar: Calendar = .current) -> [Int] {
        let cycles = blocks.filter(\.isCycle).map { $0.groupedEvents.flatMap(\.events) }
        var starts = Set(cycles.compactMap { firstPeriodDay(in: $0, calendar: calendar) })
        let running = firstPeriodDay(in: events, calendar: calendar)
        if let running {
            starts.insert(running)
        } else if let newest = starts.max(),
                  let last = cycles.first(where: { firstPeriodDay(in: $0, calendar: calendar) == newest })?.map(\.date).max(),
                  let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: last)) {
            starts.insert(next)
        }
        let sorted = starts.sorted()
        return zip(sorted, sorted.dropFirst()).compactMap { calendar.dateComponents([.day], from: $0, to: $1).day }
    }

    /// The lengths that say something about her, the newest six of `plausible`.
    static func usable(_ lengths: [Int]) -> [Int] { Array(plausible(lengths).suffix(newest)) }

    /// `lengths` without a start logged by mistake or a stretch that holds an unlogged period.
    static func plausible(_ lengths: [Int]) -> [Int] {
        let inRange = lengths.filter { $0 >= CyclePredictionService.minimumCycleLength && $0 <= longest }
        guard inRange.count >= enough else { return inRange.filter { $0 <= longestFromFew } }
        let limit = 1.7 * median(inRange)
        return inRange.filter { Double($0) < limit }
    }

    /// Her usual cycle length: the median, or with one or two cycles their average with a typical one. Nil with none.
    static func expected(_ lengths: [Int]) -> Int? {
        let kept = usable(lengths)
        guard !kept.isEmpty else { return nil }
        if kept.count < enough { return Int((Double(kept.reduce(typical, +)) / Double(kept.count + 1)).rounded()) }
        return Int(median(kept).rounded())
    }

    private static func firstPeriodDay(in events: [Event], calendar: Calendar) -> Date? {
        events.filter { $0.eventType == .menstrual && $0.effectiveMode != .menopause }
            .map { calendar.startOfDay(for: $0.date) }.min()
    }

    private static func median(_ values: [Int]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? Double(sorted[middle - 1] + sorted[middle]) / 2 : Double(sorted[middle])
    }
}
