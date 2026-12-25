//  RunningCycleEstimate.swift
//
//  The running cycle's length as it was estimated, or set by her, before any ovulation test. Kept apart from the
//  events, so a positive or peak test can move ovulation and the next period, and taking the test back restores them.

import Foundation

struct RunningCycleEstimate: Codable, Equatable {
    /// The first day of the cycle this belongs to. For any other cycle it is ignored.
    let start: Date
    var length: Int
    /// She set the length herself: a test then moves only the fertile window, never the next period.
    var isChosen: Bool

    // MARK: Stored value

    static func load(from defaults: UserDefaults = AppGroup.defaults) -> RunningCycleEstimate? {
        defaults.data(forKey: PersistenceKeys.runningCycleEstimate).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    static func save(_ estimate: RunningCycleEstimate?, to defaults: UserDefaults = AppGroup.defaults) {
        defaults.set(estimate.flatMap { try? JSONEncoder().encode($0) }, forKey: PersistenceKeys.runningCycleEstimate)
    }

    /// What Log Period and Edit period start store. An edit that leaves the stepper alone keeps the estimate the
    /// cycle had, since the sheet may show a length that came from a test.
    static func logged(start: Date, shownLength: Int, usedStepper: Bool, editing existing: RunningCycleEstimate?) -> RunningCycleEstimate {
        RunningCycleEstimate(start: start, length: usedStepper ? shownLength : existing?.length ?? shownLength,
                             isChosen: usedStepper || existing?.isChosen == true)
    }

    // MARK: Reading the events

    /// The running cycle's first day and its length as laid out now; nil when the events are not one cycle with a
    /// period at its start and nowhere else.
    static func layout(of events: [Event], calendar: Calendar = .current) -> (start: Date, length: Int)? {
        let days = Event.generatedCycleEvents(events).map { (day: calendar.startOfDay(for: $0.date), type: $0.eventType) }
        func offset(_ from: Date, _ to: Date) -> Int { calendar.dateComponents([.day], from: from, to: to).day ?? 0 }
        guard let start = days.map(\.day).min(), let last = days.map(\.day).max(),
              let lastPeriodDay = days.filter({ $0.type == .menstrual }).map(\.day).max(),
              days.contains(where: { $0.day == start && $0.type == .menstrual }),
              offset(start, lastPeriodDay) < CycleGenerator.menstrualDays else { return nil }
        return (start, offset(start, last) + 1)
    }

    /// The day of the test that places ovulation, counted from 0: the latest peak, else the latest positive one.
    /// A test during the period says nothing.
    static func testOffset(in events: [Event], calendar: Calendar = .current) -> Int? {
        guard let start = layout(of: events, calendar: calendar)?.start else { return nil }
        func latest(_ result: PlanningInsights.TestResult) -> Int? {
            events.filter { event in
                event.effectiveMode != .menopause && !event.tags.isEmpty
                    && TagParser.split(event.tags).contains { TagParser.label(for: $0) == result.rawValue }
            }
            .compactMap { calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: $0.date)).day }
            .filter { $0 >= CycleGenerator.menstrualDays }
            .max()
        }
        return latest(.peak) ?? latest(.positive)
    }

    /// The ovulation day the running cycle is laid out with, counted from 1; nil without one.
    static func ovulationDay(in events: [Event], calendar: Calendar = .current) -> Int? {
        guard let start = layout(of: events, calendar: calendar)?.start,
              let first = events.filter({ $0.eventType == .ovulation && $0.effectiveMode != .menopause }).map(\.date).min(),
              let offset = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: first)).day else { return nil }
        return offset + 2
    }

    /// The estimate for a cycle that has none stored. With a test already in it, what came before is unknown, so its
    /// length is kept.
    static func derived(from events: [Event], calendar: Calendar = .current) -> RunningCycleEstimate? {
        layout(of: events, calendar: calendar).map {
            RunningCycleEstimate(start: $0.start, length: $0.length, isChosen: testOffset(in: events, calendar: calendar) != nil)
        }
    }

    // MARK: Layout

    /// The running cycle laid out for `estimate` and the test in it, if any: the day after the test is ovulation. Every
    /// day keeps its id and tags. Days are added without tags or, past the new end, dropped; a tagged one stays as a
    /// late day. Period days and Menopause entries are left alone. Doing it again changes nothing.
    static func apply(events: [Event], estimate: RunningCycleEstimate, calendar: Calendar = .current) -> [Event] {
        guard let current = layout(of: events, calendar: calendar), current.start == calendar.startOfDay(for: estimate.start) else { return events }
        var ovulationDay = CycleGenerator.ovulationDay(cycleLength: estimate.length)
        var length = estimate.length
        if let test = testOffset(in: events, calendar: calendar) {
            let tested = test + 2   // the day after the test, counted from 1
            if !estimate.isChosen {
                ovulationDay = tested
                length = max(tested - 1 + CycleGenerator.lutealCount(cycleLength: estimate.length), PeriodStartPlan.cycleLengthRange.lowerBound)
            } else if tested <= length {
                ovulationDay = tested
            }
        }
        let ranges = CycleGenerator.phaseRanges(cycleLength: length, ovulationDay: ovulationDay)
        func phase(_ offset: Int) -> Event.EventType { ranges.first { $0.1.contains(offset) }?.0 ?? .luteal }

        var taken = Set<Int>()
        var result = events.compactMap { event -> Event? in
            guard event.effectiveMode != .menopause,
                  let offset = calendar.dateComponents([.day], from: current.start, to: calendar.startOfDay(for: event.date)).day else { return event }
            taken.insert(offset)
            guard event.eventType != .menstrual else { return event }
            var event = event
            if offset >= length {
                guard !event.isLateCarrier else { return event }
                guard !event.tags.isEmpty else { return nil }
                event.eventType = .luteal
                event.note = Event.lateDayNote
                return event
            }
            let new = phase(offset)
            guard new != .menstrual else { return event }
            if event.isLateCarrier || event.note == CycleGenerator.note(event.eventType, offset: offset) {
                event.note = CycleGenerator.note(new, offset: offset)
            }
            event.eventType = new
            return event
        }
        // Only past the old end: a day she deleted inside the cycle stays deleted.
        for offset in current.length..<max(length, current.length) where !taken.contains(offset) {
            guard let date = calendar.date(byAdding: .day, value: offset, to: current.start) else { continue }
            result.append(Event(eventType: phase(offset), date: date, note: CycleGenerator.note(phase(offset), offset: offset)))
        }
        return result
    }
}
