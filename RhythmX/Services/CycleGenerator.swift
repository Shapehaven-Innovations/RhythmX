//  CycleGenerator.swift

import Foundation

enum CycleGenerator {
    static let menstrualDays = 5

    /// Days from ovulation to the next period, by cycle length. The part after ovulation changes little; a long
    /// cycle is long before it (Bull 2019, docs/research/cycle-forecast-research.md, step 7).
    static func lutealCount(cycleLength: Int) -> Int {
        switch cycleLength {
        case ...24: return 12
        case 25...30: return 13
        default: return 14
        }
    }

    /// The estimated ovulation day, 1 being the first day of the period: counted back from the next period.
    static func ovulationDay(cycleLength: Int) -> Int {
        max(cycleLength + 1 - lutealCount(cycleLength: cycleLength), menstrualDays + 2)
    }

    /// Day-offset ranges per phase. The ovulation phase is the estimated day with one day on each side.
    static func phaseRanges(cycleLength: Int) -> [(Event.EventType, Range<Int>)] {
        phaseRanges(cycleLength: cycleLength, ovulationDay: ovulationDay(cycleLength: cycleLength))
    }

    static func phaseRanges(cycleLength: Int, ovulationDay: Int) -> [(Event.EventType, Range<Int>)] {
        let first = ovulationDay - 2
        return [
            (.menstrual, 0..<menstrualDays),
            (.follicular, menstrualDays..<first),
            (.ovulation, first..<(first + 3)),
            (.luteal, (first + 3)..<max(first + 3, cycleLength))
        ]
    }

    static func note(_ phase: Event.EventType, offset: Int) -> String {
        "\(phase.rawValue.capitalized) day \(offset + 1)"
    }

    /// The running cycle in today's layout: a cycle saved by an earlier version had ovulation on days 14 to 16
    /// whatever its length. Every day keeps its id, date, tags and mode; period days, late days and Menopause
    /// entries are left alone. Doing it again changes nothing.
    static func rephased(_ events: [Event], calendar: Calendar = .current) -> [Event] {
        let cycle = Event.generatedCycleEvents(events).map { (day: calendar.startOfDay(for: $0.date), type: $0.eventType) }
        func offset(_ from: Date, _ to: Date) -> Int { calendar.dateComponents([.day], from: from, to: to).day ?? 0 }
        // Only one cycle: a period at its start and nowhere else.
        guard let start = cycle.map(\.day).min(), let last = cycle.map(\.day).max(),
              let lastPeriodDay = cycle.filter({ $0.type == .menstrual }).map(\.day).max(),
              cycle.contains(where: { $0.day == start && $0.type == .menstrual }),
              offset(start, lastPeriodDay) < menstrualDays else { return events }
        let ranges = phaseRanges(cycleLength: offset(start, last) + 1)
        return events.map { event in
            guard event.effectiveMode != .menopause, !event.isLateCarrier, event.eventType != .menstrual else { return event }
            let day = offset(start, calendar.startOfDay(for: event.date))
            guard let phase = ranges.first(where: { $0.1.contains(day) })?.0, phase != .menstrual,
                  phase != event.eventType else { return event }
            var event = event
            if event.note == note(event.eventType, offset: day) { event.note = note(phase, offset: day) }
            event.eventType = phase
            return event
        }
    }

    static func events(startDate: Date, cycleLength: Int = 28) -> [Event] {
        var result: [Event] = []
        for (phase, range) in phaseRanges(cycleLength: cycleLength) {
            for offset in range {
                guard let date = Calendar.current.date(byAdding: .day, value: offset, to: startDate) else { continue }
                result.append(Event(
                    eventType: phase,
                    date: date,
                    note: note(phase, offset: offset)
                ))
            }
        }
        return result
    }

    static func dayCounts(cycleLength: Int) -> [Event.EventType: Int] {
        var counts: [Event.EventType: Int] = [:]
        for (phase, range) in phaseRanges(cycleLength: cycleLength) { counts[phase] = range.count }
        return counts
    }
}
