//  BasalTempGraph.swift
//
//  The data behind the Today temperature card: exact readings (tags and Apple Health), and the days that only
//  have a Low, Medium or High level. An exact reading wins over a level on the same day. The last cycle's exact
//  readings are laid over this one day by day, and a run of higher days is found with the usual three over six rule.

import Foundation

struct BasalTempGraph: Equatable {
    enum Level: Int, CaseIterable {
        case low = 1
        case medium = 2
        case high = 3

        /// The stored values of the level tags. "Elevated BBT" (older logs, the widget) counts as high.
        init?(tagValue: String) {
            switch tagValue {
            case "Low BBT": self = .low
            case "Medium BBT": self = .medium
            case "High BBT", "Elevated BBT": self = .high
            default: return nil
            }
        }

        var title: String {
            switch self {
            case .low: return "Low"
            case .medium: return "Medium"
            case .high: return "High"
            }
        }
    }

    struct LevelPoint: Equatable, Identifiable {
        let date: Date
        let level: Level
        var id: Date { date }
    }

    /// The running cycle on the graph: its first day and how many days to draw.
    struct CycleSpan: Equatable {
        let start: Date
        let length: Int
    }

    /// Days that stayed higher than the six readings before them.
    struct HigherDays: Equatable {
        let first: Date
        let last: Date
        let days: Int
        /// The latest reading is still one of them.
        let isOngoing: Bool
    }

    /// One per day, oldest first.
    let readings: [PlanningInsights.TempPoint]
    let levels: [LevelPoint]
    /// nil when no cycle has been logged.
    var cycle: CycleSpan?
    /// The last cycle's readings, moved onto this cycle's days.
    var previous: [PlanningInsights.TempPoint] = []
    /// The last cycle's days with only a level, moved the same way.
    var previousLevels: [LevelPoint] = []
    var higher: HigherDays?

    /// Nothing logged in the days shown. The last cycle may still be there to draw.
    var isEmpty: Bool { readings.isEmpty && levels.isEmpty }
    var hasPrevious: Bool { !previous.isEmpty || !previousLevels.isEmpty }

    /// First to last day with anything to draw.
    var dateRange: ClosedRange<Date>? {
        let dates = readings.map(\.date) + levels.map(\.date)
        guard let first = dates.min(), let last = dates.max() else { return nil }
        return first...last
    }

    /// Days shown when no cycle has been logged.
    static let daysWithoutCycle = 35

    /// The current cycle so far: from the latest period start on or before `today`, or the last
    /// `daysWithoutCycle` days when there is none.
    static func range(events: [Event], today: Date, calendar: Calendar = .current) -> ClosedRange<Date> {
        let end = calendar.startOfDay(for: today)
        let fallback = calendar.date(byAdding: .day, value: 1 - daysWithoutCycle, to: end) ?? end
        return (cycleStart(events: events, today: today, calendar: calendar) ?? fallback)...end
    }

    private static func cycleStart(events: [Event], today: Date, calendar: Calendar) -> Date? {
        let end = calendar.startOfDay(for: today)
        let menstrual = Set(events.filter { $0.eventType == .menstrual }.map { calendar.startOfDay(for: $0.date) })
        return menstrual.filter { day in
            guard day <= end, let previous = calendar.date(byAdding: .day, value: -1, to: day) else { return false }
            return !menstrual.contains(previous)
        }.max()
    }

    /// `events` are the cycle events; `temperatures` are tagged and Apple Health readings. Only the current
    /// cycle is kept. A day with two levels shows the higher one.
    /// `previousCycle` is drawn only when it ended where this one starts; `expectedLength` is this cycle's
    /// estimated length.
    static func make(events: [Event], temperatures: [PlanningInsights.TempPoint], today: Date,
                     previousCycle: CycleHistory.Cycle? = nil, expectedLength: Int? = nil,
                     calendar: Calendar = .current) -> BasalTempGraph {
        let shown = range(events: events, today: today, calendar: calendar)
        var exact: [Date: PlanningInsights.TempPoint] = [:]
        for point in temperatures {
            let day = calendar.startOfDay(for: point.date)
            if shown.contains(day) { exact[day] = point }
        }

        var levels: [Date: Level] = [:]
        for event in events {
            let day = calendar.startOfDay(for: event.date)
            guard shown.contains(day), exact[day] == nil else { continue }
            for raw in TagParser.split(event.tags) {
                let pick = TagFormLogic.pick(fromRaw: raw)
                guard pick.category == .basalTemp, let level = Level(tagValue: pick.value) else { continue }
                if level.rawValue > levels[day]?.rawValue ?? 0 { levels[day] = level }
            }
        }

        let readings = exact.values.sorted { $0.date < $1.date }
        var span: CycleSpan?
        var previous: [PlanningInsights.TempPoint] = []
        var previousLevels: [LevelPoint] = []
        if let start = cycleStart(events: events, today: today, calendar: calendar) {
            let soFar = (calendar.dateComponents([.day], from: start, to: shown.upperBound).day ?? 0) + 1
            let length = max(soFar, expectedLength ?? 0)
            span = CycleSpan(start: start, length: length)
            if let previousCycle, calendar.date(byAdding: .day, value: previousCycle.length, to: previousCycle.start) == start {
                (previous, previousLevels) = moved(previousCycle, onto: start, length: length, temperatures: temperatures, calendar: calendar)
            }
        }
        // Celsius and Fahrenheit never share a scale.
        if let first = readings.first { previous = previous.filter { isFahrenheit($0.value) == isFahrenheit(first.value) } }
        return BasalTempGraph(
            readings: readings,
            levels: levels.map { LevelPoint(date: $0.key, level: $0.value) }.sorted { $0.date < $1.date },
            cycle: span, previous: previous, previousLevels: previousLevels, higher: higherDays(readings, calendar: calendar))
    }

    private static func isFahrenheit(_ value: Double) -> Bool { value > 50 }

    /// `cycle`'s exact readings, and the levels of its other days, on the days of a cycle that starts on `start`; a logged tag wins over Health.
    private static func moved(_ cycle: CycleHistory.Cycle, onto start: Date, length: Int,
                              temperatures: [PlanningInsights.TempPoint], calendar: Calendar) -> ([PlanningInsights.TempPoint], [LevelPoint]) {
        var byDay: [Int: Double] = [:]
        var levels: [Int: Level] = [:]
        for point in temperatures {
            guard let offset = calendar.dateComponents([.day], from: cycle.start, to: calendar.startOfDay(for: point.date)).day,
                  (0..<cycle.length).contains(offset) else { continue }
            byDay[offset + 1] = point.value
        }
        for entry in cycle.entries {
            let pick = TagFormLogic.pick(fromRaw: entry.raw)
            guard pick.category == .basalTemp else { continue }
            if let value = PlanningInsights.temperature(from: pick.value) {
                byDay[entry.day] = value
            } else if let level = Level(tagValue: pick.value), level.rawValue > levels[entry.day]?.rawValue ?? 0 {
                levels[entry.day] = level
            }
        }
        func date(_ day: Int) -> Date? { day <= length ? calendar.date(byAdding: .day, value: day - 1, to: start) : nil }
        return (byDay.sorted { $0.key < $1.key }.compactMap { day, value in date(day).map { PlanningInsights.TempPoint(date: $0, value: value) } },
                levels.filter { byDay[$0.key] == nil }.sorted { $0.key < $1.key }
                    .compactMap { day, level in date(day).map { LevelPoint(date: $0, level: level) } })
    }

    // MARK: - Higher days

    /// Three days in a row above all of the six readings before them, the third by at least 0.2 C (0.4 F), and
    /// every day after them that stays above. Readings more than two days apart end the run.
    static func higherDays(_ all: [PlanningInsights.TempPoint], calendar: Calendar = .current) -> HigherDays? {
        // Celsius and Fahrenheit are never compared: the latest reading's scale counts.
        let readings = all.filter { isFahrenheit($0.value) == isFahrenheit(all.last?.value ?? 0) }
        func gap(_ a: Int, _ b: Int) -> Int { calendar.dateComponents([.day], from: readings[a].date, to: readings[b].date).day ?? 0 }
        guard readings.count >= 9 else { return nil }
        for first in 6...(readings.count - 3) {
            let before = readings[(first - 6)..<first].map(\.value).max() ?? 0
            let rise = isFahrenheit(before) ? 0.4 : 0.2
            guard gap(first - 6, first) <= 10, gap(first, first + 2) == 2,
                  readings[first...(first + 2)].allSatisfy({ $0.value > before }),
                  readings[first + 2].value >= before + rise - 0.0001 else { continue }
            var last = first + 2
            while last + 1 < readings.count, readings[last + 1].value > before, gap(last, last + 1) <= 2 { last += 1 }
            return HigherDays(first: readings[first].date, last: readings[last].date, days: gap(first, last) + 1,
                              isOngoing: last == readings.count - 1)
        }
        return nil
    }

    /// The line under the card's title.
    func caption(includesHealth: Bool) -> String {
        let health = includesHealth ? " Includes readings from Apple Health." : ""
        if isEmpty, hasPrevious { return "Nothing logged this cycle yet. Your last cycle stays on the graph to compare with." }
        guard let higher else { return "This cycle. A sustained rise usually follows ovulation." + health }
        return "Your temperature \(higher.isOngoing ? "has stayed" : "was") higher for \(higher.days) days. "
            + "A rise like this usually follows ovulation." + health
    }
}
