//  BasalTempGraph.swift
//
//  The data behind the Today temperature card: exact readings (tags and Apple Health), and the days that only
//  have a Low, Medium or High level. An exact reading wins over a level on the same day.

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

    /// One per day, oldest first.
    let readings: [PlanningInsights.TempPoint]
    let levels: [LevelPoint]

    var isEmpty: Bool { readings.isEmpty && levels.isEmpty }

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
        let menstrual = Set(events.filter { $0.eventType == .menstrual }.map { calendar.startOfDay(for: $0.date) })
        let start = menstrual.filter { day in
            guard day <= end, let previous = calendar.date(byAdding: .day, value: -1, to: day) else { return false }
            return !menstrual.contains(previous)
        }.max()
        let fallback = calendar.date(byAdding: .day, value: 1 - daysWithoutCycle, to: end) ?? end
        return (start ?? fallback)...end
    }

    /// `events` are the cycle events; `temperatures` are tagged and Apple Health readings. Only the current
    /// cycle is kept. A day with two levels shows the higher one.
    static func make(events: [Event], temperatures: [PlanningInsights.TempPoint], today: Date,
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

        return BasalTempGraph(
            readings: exact.values.sorted { $0.date < $1.date },
            levels: levels.map { LevelPoint(date: $0.key, level: $0.value) }.sorted { $0.date < $1.date })
    }
}
