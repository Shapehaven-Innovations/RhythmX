//  CyclePredictionService.swift

import Foundation

struct CyclePredictionService {
    /// Archived blocks shorter than this are not a real cycle (most likely a period start logged by mistake
    /// and then logged again), so they never take part in the average.
    static let minimumCycleLength = 15

    static func predictedStartDate(from archives: [ArchivedDataBlock]) -> Date? {
        // Menopause blocks have no cycle to predict from, whatever the caller passed in.
        let archives = archives.filter { $0.effectiveMode != .menopause }
        guard !archives.isEmpty else { return nil }

        let lengths: [Int] = archives.filter(\.isCycle).compactMap { block -> Int? in
            let allDates = block.groupedEvents.flatMap { $0.events }.map { $0.date }
            guard let first = allDates.min(), let last = allDates.max() else { return nil }
            let days = Calendar.current.dateComponents([.day], from: first, to: last).day.map { $0 + 1 }
            return days
        }.filter { $0 >= minimumCycleLength }

        guard !lengths.isEmpty else { return nil }
        let avgLength = lengths.reduce(0, +) / lengths.count

        let sortedByDate = archives.sorted { $0.date < $1.date }
        // A block can hold only tagged days kept from a corrected period start; it opens no cycle.
        guard let lastBlock = sortedByDate.last(where: { block in
            block.groupedEvents.contains { $0.eventType == .menstrual && !$0.events.isEmpty }
        }) else { return nil }
        let lastCycleDates = lastBlock.groupedEvents
            .filter { $0.eventType == .menstrual }
            .flatMap { $0.events }
            .map { $0.date }
        guard let lastStart = lastCycleDates.min() else { return nil }

        return Calendar.current.date(byAdding: .day, value: avgLength, to: lastStart)
    }

    /// The next period estimate every screen and reminder uses: the running cycle's start plus its length, and only
    /// with no running cycle the finished ones. Finished cycles alone point at a period that has already started.
    static func nextPeriodStart(events: [Event], archivedBlocks: [ArchivedDataBlock], calendar: Calendar = .current) -> Date? {
        // Late-day carriers never stretch the current cycle (`InsightsViewModel.cycleStats`).
        let dates = events.filter { $0.effectiveMode != .menopause && !$0.isLateCarrier }.map { calendar.startOfDay(for: $0.date) }
        if let first = dates.min(), let last = dates.max() {
            let span = (calendar.dateComponents([.day], from: first, to: last).day ?? 0) + 1
            return calendar.date(byAdding: .day, value: span, to: first)
        }
        return predictedStartDate(from: archivedBlocks).map { calendar.startOfDay(for: $0) }
    }

    /// Days from `today` to the next period estimate; negative once it has passed.
    static func daysUntilNextPeriod(events: [Event], archivedBlocks: [ArchivedDataBlock], today: Date = Date()) -> Int? {
        nextPeriodStart(events: events, archivedBlocks: archivedBlocks)
            .flatMap { Calendar.current.dateComponents([.day], from: today.startOfDay, to: $0).day }
    }
}
