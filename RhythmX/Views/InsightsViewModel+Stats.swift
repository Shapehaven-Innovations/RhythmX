// RhythmX/Views/InsightsViewModel+Stats.swift
import Foundation

extension InsightsViewModel {

    struct CycleStats: Equatable {
        var averageCycleLength: Int?
        var averagePeriodLength: Int?
        var currentCycleDay: Int?
        var currentPhase: Event.EventType?
        var nextPeriodEstimate: Date?
        /// The running cycle's own length, the one the next period date is counted from; not the average.
        var currentCycleLength: Int?
    }

    func cycleStats(today: Date = Date()) -> CycleStats {
        // Late-day carriers hold tags only: they never stretch the current cycle, so the next-period estimate
        // stays on the generated days and the period reads late.
        let currentDates = events.filter { !$0.isLateCarrier }.map(\.date)
        let currentStart = currentDates.min()?.startOfDay
        let currentSpan = Self.spanDays(currentDates)

        // Cycle length: archived cycles when present, else the current one.
        // Blocks under `CyclePredictionService.minimumCycleLength` days are not real cycles and are left out.
        // Archived late days do count: the finished cycle really lasted that long.
        let archivedSpans = archivedBlocks.filter(\.isCycle).compactMap {
            Self.spanDays($0.groupedEvents.flatMap { $0.events }.map(\.date))
        }.filter { $0 >= CyclePredictionService.minimumCycleLength }
        let cycleLengths = archivedSpans.isEmpty ? (currentSpan.map { [$0] } ?? []) : archivedSpans

        // Period length: count of menstrual days.
        let archivedPeriods = archivedBlocks.compactMap { block -> Int? in
            let n = block.groupedEvents.filter { $0.eventType == .menstrual }.reduce(0) { $0 + $1.events.count }
            return n > 0 ? n : nil
        }
        let currentPeriod = events.filter { $0.eventType == .menstrual }.count
        let periodLengths = archivedPeriods.isEmpty ? (currentPeriod > 0 ? [currentPeriod] : []) : archivedPeriods

        var day: Int?
        var phase: Event.EventType?
        if let start = currentStart, let span = currentSpan {
            let offset = Calendar.current.dateComponents([.day], from: start, to: today.startOfDay).day ?? -1
            if offset >= 0 && offset < span {
                day = offset + 1
                phase = events.first { $0.date.startOfDay == today.startOfDay }?.eventType
            } else if offset >= span && offset < span + Event.maxLateDays {
                // A late period: the luteal phase goes on until the period is logged, up to the cap.
                day = offset + 1
                phase = .luteal
            }
        }

        let next: Date?
        if let start = currentStart, let span = currentSpan {
            next = Calendar.current.date(byAdding: .day, value: span, to: start)
        } else {
            next = CyclePredictionService.predictedStartDate(from: archivedBlocks)
        }

        return CycleStats(
            averageCycleLength: Self.average(cycleLengths),
            averagePeriodLength: Self.average(periodLengths),
            currentCycleDay: day,
            currentPhase: phase,
            nextPeriodEstimate: next,
            currentCycleLength: currentSpan
        )
    }

    private static func spanDays(_ dates: [Date]) -> Int? {
        guard let first = dates.min(), let last = dates.max() else { return nil }
        let d = Calendar.current.dateComponents([.day], from: first.startOfDay, to: last.startOfDay).day ?? 0
        return d + 1
    }

    private static func average(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        return Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
    }
}
