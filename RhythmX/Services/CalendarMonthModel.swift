//  CalendarMonthModel.swift

import Foundation

struct CalendarDay: Identifiable, Equatable {
    let date: Date
    let number: Int
    var id: Date { date }
}

struct CalendarMonthModel {
    let calendar: Calendar
    let monthStart: Date

    init(containing date: Date, calendar: Calendar = .current) {
        self.calendar = calendar
        self.monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: date))!
    }

    func adding(months: Int) -> CalendarMonthModel {
        CalendarMonthModel(
            containing: calendar.date(byAdding: .month, value: months, to: monthStart)!,
            calendar: calendar
        )
    }

    var title: String { monthStart.formatted(.dateTime.month(.wide).year()) }

    /// Whole weeks. nil entries are leading and trailing blanks.
    var cells: [CalendarDay?] {
        let dayCount = calendar.range(of: .day, in: .month, for: monthStart)!.count
        let weekday = calendar.component(.weekday, from: monthStart)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var result: [CalendarDay?] = Array(repeating: nil, count: leading)
        for d in 0..<dayCount {
            result.append(CalendarDay(date: calendar.date(byAdding: .day, value: d, to: monthStart)!, number: d + 1))
        }
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }

    var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let shift = calendar.firstWeekday - 1
        return Array(symbols[shift...] + symbols[..<shift])
    }
}

enum CalendarPhaseLookup {
    /// The logged phase of `date`. With `today`, a late day with no carrier (`Event.isLateDay`) reads luteal,
    /// as on Today and in the week strip; without it only logged days have a phase.
    static func phase(on date: Date, events: [Event], today: Date? = nil,
                      calendar: Calendar = .current) -> Event.EventType? {
        if let event = events.first(where: { calendar.isDate($0.date, inSameDayAs: date) }) { return event.eventType }
        guard let today else { return nil }
        return Event.isLateDay(date, events: events, today: today, calendar: calendar) ? .luteal : nil
    }

    /// Phase per start-of-day, live events first, then archived cycle blocks. Menopause carriers never supply a
    /// phase. The first event seen for a day wins, as in `phase(on:events:)`.
    static func phaseByDay(events: [Event], archivedBlocks: [ArchivedDataBlock],
                           calendar: Calendar = .current) -> [Date: Event.EventType] {
        var map: [Date: Event.EventType] = [:]
        let archived = archivedBlocks.filter { $0.effectiveMode != .menopause }
            .flatMap { $0.groupedEvents.flatMap(\.events) }
        for event in events + archived where event.effectiveMode != .menopause {
            let key = calendar.startOfDay(for: event.date)
            if map[key] == nil { map[key] = event.eventType }
        }
        return map
    }

    /// What the calendar paints: the running and the finished cycles, with late days up to `today` or the next
    /// period start as luteal. A gap too long for one cycle (an unlogged period, a deleted cycle, time in Menopause
    /// mode) stays empty. Tag-only blocks left by a corrected or removed period paint nothing.
    static func calendarPhases(events: [Event], archivedBlocks: [ArchivedDataBlock], today: Date,
                               calendar: Calendar = .current) -> [Date: Event.EventType] {
        let finished = archivedBlocks.filter(\.isCycle)
        var map = phaseByDay(events: events, archivedBlocks: finished, calendar: calendar)
        func dates(_ events: [Event], _ include: (Event) -> Bool) -> [Date] {
            events.filter { $0.effectiveMode != .menopause && include($0) }.map { calendar.startOfDay(for: $0.date) }
        }
        let cycles = (finished.map { $0.groupedEvents.flatMap(\.events) } + [events])
            .compactMap { cycle -> (start: Date, last: Date)? in
                guard let start = dates(cycle, { $0.eventType == .menstrual }).min(),
                      let last = dates(cycle, { !$0.isLateCarrier }).max() else { return nil }
                return (start, last)
            }
            .sorted { $0.start < $1.start }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: today)) ?? today
        let lengths = Set(CycleLength.plausible(zip(cycles, cycles.dropFirst()).compactMap {
            calendar.dateComponents([.day], from: $0.start, to: $1.start).day
        }))
        for (index, cycle) in cycles.enumerated() {
            let isLatest = index == cycles.count - 1
            // Without a running cycle the newest finished one is over; it has no late days.
            if isLatest, dates(events, { $0.eventType == .menstrual }).isEmpty { continue }
            if !isLatest, let length = calendar.dateComponents([.day], from: cycle.start, to: cycles[index + 1].start).day,
               !lengths.contains(length) { continue }
            let end = isLatest ? tomorrow : cycles[index + 1].start
            for offset in 1...Event.maxLateDays {
                guard let day = calendar.date(byAdding: .day, value: offset, to: cycle.last), day < end else { break }
                if map[day] == nil { map[day] = .luteal }
            }
        }
        return map
    }

    /// True when `date` is one of the `length` predicted period days from `start`. With `today`, a day before
    /// today is never predicted (the past is not painted).
    static func isPredictedPeriod(_ date: Date, start: Date?, length: Int = 5, today: Date? = nil,
                                  calendar: Calendar = .current) -> Bool {
        guard let start else { return false }
        if let today, calendar.startOfDay(for: date) < calendar.startOfDay(for: today) { return false }
        let d = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: date)).day ?? -1
        return d >= 0 && d < length
    }
}
