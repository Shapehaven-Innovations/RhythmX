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
