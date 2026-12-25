//  CycleOverview.swift
//  Everything the Your cycle sheet says: the moon wheel, what is coming up (her usual symptom days, the estimated
//  period and ovulation), her last finished cycles beside this one, and what she logged in this one. Only her own
//  logs and the app's one estimate; nothing about a pattern before `CycleHistory.minimumCycles`. Pure.

import Foundation

struct CycleOverview: Equatable {
    struct WheelDay: Equatable, Identifiable {
        enum Mark: Equatable {
            case dot
            /// The phase's moon, on its middle day.
            case moon
            case today
            /// Under a moon or right beside one.
            case hidden
        }

        let day: Int
        let phase: Event.EventType
        let mark: Mark
        let isAhead: Bool

        var id: Int { day }
    }

    struct Upcoming: Equatable, Identifiable {
        enum Kind: Hashable {
            case symptom(String)
            case fertile
            case period
            case ovulation
        }

        let kind: Kind
        let title: String
        let detail: String
        /// The phase whose moon stands in front.
        let phase: Event.EventType
        /// nil when there is no day to name: a late period, or a window that is open now.
        let date: Date?

        var id: Kind { kind }
    }

    /// A finished cycle.
    struct Bar: Equatable, Identifiable {
        let start: Date
        let length: Int
        var id: Date { start }
    }

    struct LoggedDay: Equatable, Identifiable {
        let day: Int
        let count: Int
        var id: Int { day }
    }

    let day: Int
    /// The estimated length of this cycle.
    let length: Int
    let phase: Event.EventType
    let wheel: [WheelDay]
    let periodLine: String
    let upcoming: [Upcoming]
    /// Oldest first.
    let bars: [Bar]
    let soFar: [LoggedDay]
    let soFarLine: String

    /// A symptom's logs count as the same days when they fall within this many days.
    static let usualWindow = 3
    static let maxUsual = 2

    /// "Luteal, estimated": the period is logged, the phases after it are worked out.
    var phaseLine: String { phase.rawValue.capitalized + (phase == .menstrual ? "" : ", estimated") }

    /// nil without a running cycle. `hidesOvulation`: `FertileOverrides.hidesEstimate`.
    static func make(history: CycleHistory, events: [Event], snapshot: PhaseWidgetSnapshot, mode: TrackingMode, today: Date,
                     hidesOvulation: Bool = false, calendar: Calendar = .current) -> CycleOverview? {
        guard mode != .menopause, let day = snapshot.cycleDay, let phase = snapshot.phase, let start = snapshot.cycleStartDate else { return nil }
        let length = snapshot.cycleLength ?? snapshot.averageCycleLength ?? day
        // As the Calendar has it: a test can have moved it.
        let ovulationDay = RunningCycleEstimate.ovulationDay(in: events, calendar: calendar) ?? CycleGenerator.ovulationDay(cycleLength: length)
        let soFar = loggedDays(events: events, start: start, through: day, calendar: calendar)
        return CycleOverview(
            day: day, length: length, phase: phase, wheel: wheel(day: day, length: length, ovulationDay: ovulationDay),
            periodLine: periodLine(until: snapshot.daysUntilNext, late: snapshot.overdueDays),
            upcoming: upcoming(history: history, snapshot: snapshot, ovulationDay: hidesOvulation ? nil : ovulationDay, mode: mode,
                               today: today, calendar: calendar),
            bars: history.cycles.map { Bar(start: $0.start, length: $0.length) },
            soFar: soFar.days, soFarLine: soFar.line)
    }

    // MARK: - Wheel

    static func wheel(day today: Int, length: Int, ovulationDay: Int? = nil) -> [WheelDay] {
        let total = max(length, today)
        // The expected length places the phases; the days a period is late by are luteal.
        let ovulationDay = ovulationDay ?? CycleGenerator.ovulationDay(cycleLength: length)
        let ranges = CycleGenerator.phaseRanges(cycleLength: length, ovulationDay: ovulationDay).map { ($0.0, $0.0 == .luteal ? $0.1.lowerBound..<max($0.1.lowerBound, total) : $0.1) }
        func phase(_ day: Int) -> Event.EventType { ranges.first { $0.1.contains(day - 1) }?.0 ?? .luteal }
        // Today carries its own phase's moon. In a short cycle another moon can fall next to it: that one is left out.
        let moons = Set(ranges.filter { $0.0 != phase(today) && !$0.1.isEmpty }.map { ($0.1.lowerBound + 1 + $0.1.upperBound + 1) / 2 }
            .filter { abs($0 - today) > 1 })
        let covered = moons.union([today]).reduce(into: Set<Int>()) { $0.formUnion([$1 == 1 ? total : $1 - 1, $1, $1 == total ? 1 : $1 + 1]) }
        return (1...total).map { day in
            let mark: WheelDay.Mark = day == today ? .today : moons.contains(day) ? .moon : covered.contains(day) ? .hidden : .dot
            return WheelDay(day: day, phase: phase(day), mark: mark, isAhead: day > today)
        }
    }

    // MARK: - Words

    static func periodLine(until: Int?, late: Int?) -> String {
        if let late { return "\(late) \(late == 1 ? "day" : "days") later than estimated" }
        switch until {
        case nil: return ""
        case 0?:  return "Period may start today"
        case 1?:  return "Period may start tomorrow"
        case let days?: return "Period in about \(days) days"
        }
    }

    /// The two sentences under the wheel, the first one in bold.
    static func moodLine(for phase: Event.EventType) -> (lead: String, rest: String) {
        switch phase {
        case .menstrual:  return ("Rest and renew.", "Be kind to your body.")
        case .follicular: return ("A fresh start.", "Notice what feels good.")
        case .ovulation:  return ("Full bloom.", "Notice how you feel today.")
        case .luteal:     return ("Turn inward.", "Go gently before your period.")
        }
    }

    // MARK: - Coming up

    private static func upcoming(history: CycleHistory, snapshot: PhaseWidgetSnapshot, ovulationDay: Int?, mode: TrackingMode,
                                 today: Date, calendar: Calendar = .current) -> [Upcoming] {
        guard let day = snapshot.cycleDay, let start = snapshot.cycleStartDate else { return [] }
        let length = snapshot.cycleLength ?? snapshot.averageCycleLength ?? day
        if let late = snapshot.overdueDays {
            return [Upcoming(kind: .period, title: "Your period is \(late) \(late == 1 ? "day" : "days") later than estimated",
                             detail: "Log it when it starts", phase: .menstrual, date: nil)]
        }
        let todayStart = calendar.startOfDay(for: today)
        func date(_ days: Int, after start: Date) -> Date? { calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: start)) }

        var rows: [Upcoming] = []
        if let next = snapshot.nextPeriodDate {
            rows.append(Upcoming(kind: .period, title: "Period may start", detail: spreadLine(history: history, length: length),
                                 phase: .menstrual, date: calendar.startOfDay(for: next)))
        }
        // The next cycle's is counted from her usual length.
        let nextOvulation = CycleGenerator.ovulationDay(cycleLength: snapshot.averageCycleLength ?? length)
        if let ovulationDay, let when = day < ovulationDay ? date(ovulationDay - 1, after: start)
            : snapshot.nextPeriodDate.flatMap({ date(nextOvulation - 1, after: $0) }) {
            rows.append(Upcoming(kind: .ovulation, title: "Ovulation may be near", detail: "Estimate only", phase: .ovulation, date: when))
        }
        rows += usualDays(history: history, after: day, length: length).compactMap { usual -> Upcoming? in
            let when = usual.isNextCycle ? snapshot.nextPeriodDate.flatMap { date(usual.day - 1, after: $0) } : date(usual.day - 1, after: start)
            return when.map {
                Upcoming(kind: .symptom(usual.label), title: "Your usual \(usual.label) days",
                         detail: "\(usual.cycles) of \(history.lastCyclesText)", phase: usual.phase, date: $0)
            }
        }
        .sorted { ($0.date ?? todayStart) < ($1.date ?? todayStart) }
        .prefix(maxUsual)

        if mode == .planning {
            if snapshot.isFertileToday {
                rows.append(Upcoming(kind: .fertile, title: "You may be in your fertile window", detail: "Estimate only",
                                     phase: .ovulation, date: nil))
            } else if let days = snapshot.fertileStartsIn {
                rows.append(Upcoming(kind: .fertile, title: "Your fertile window may open", detail: "Estimate only",
                                     phase: .ovulation, date: date(days, after: today)))
            }
        }
        return rows.enumerated().sorted { a, b in
            let first = a.element.date ?? todayStart, second = b.element.date ?? todayStart
            return first != second ? first < second : a.offset < b.offset
        }.map(\.element)
    }

    /// How far her finished cycles were from the length this one is estimated at.
    private static func spreadLine(history: CycleHistory, length: Int) -> String {
        let lengths = history.cycles.map(\.length).filter { $0 <= FlowInsights.longGap }
        guard lengths.count >= CycleHistory.minimumCycles, let spread = lengths.map({ abs($0 - length) }).max() else { return "Estimate only" }
        guard spread > 0 else { return "Like \(CycleHistory.lastCyclesText(lengths.count))" }
        return "Give or take \(spread) \(spread == 1 ? "day" : "days"), from your cycles"
    }

    private struct Usual {
        let label: String
        let day: Int
        let cycles: Int
        let isNextCycle: Bool
        let phase: Event.EventType
    }

    /// The next days each symptom, mood or craving came up on in at least three, and most, of her cycles.
    private static func usualDays(history: CycleHistory, after today: Int, length: Int) -> [Usual] {
        guard history.hasEnough else { return [] }
        let needed = max(CycleHistory.minimumCycles, Int((Double(history.cycles.count) * 0.6).rounded(.up)))
        let ranges = CycleGenerator.phaseRanges(cycleLength: length)
        // Tired and Low Energy are already counted under Fatigue.
        let hidden = CycleHistory.counted(as: EnergyHistory.fatigue).subtracting([EnergyHistory.fatigue.raw]).union([FlowInsights.flowTag])
        let picks = [TagCategory.symptom, .mood, .dietary].flatMap { category in
            (TagLibrary.tags[category] ?? []).map { TagPick(category: category, value: $0) }
        }.filter { !hidden.contains($0.raw) }

        return picks.compactMap { pick -> Usual? in
            let placed = history.placedDays(for: CycleHistory.counted(as: pick), inCycleOf: length)
            func best(from first: Int) -> (day: Int, cycles: Int)? {
                guard first <= length else { return nil }
                var best: (day: Int, cycles: Int)?
                for day in first...length where placed.contains(where: { $0.contains(day) }) {
                    let hits = placed.filter { !$0.isDisjoint(with: day..<(day + usualWindow)) }.count
                    if hits >= needed, hits > best?.cycles ?? 0 { best = (day, hits) }
                }
                return best
            }
            let here = best(from: today + 1)
            guard let found = here ?? best(from: 1) else { return nil }
            return Usual(label: pick.value, day: found.day, cycles: found.cycles, isNextCycle: here == nil,
                         phase: ranges.first { $0.1.contains(found.day - 1) }?.0 ?? .luteal)
        }
    }

    // MARK: - This cycle so far

    /// Every tag counts toward a day; only tags that may be named (`InsightFacts.isSurfaceable`) are.
    private static func loggedDays(events: [Event], start: Date, through day: Int, calendar: Calendar) -> (days: [LoggedDay], line: String) {
        var counts = Array(repeating: 0, count: day)
        var tagDays: [String: Set<Int>] = [:]
        for event in events where event.effectiveMode != .menopause {
            guard let offset = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: event.date)).day,
                  counts.indices.contains(offset) else { continue }
            let raws = TagParser.split(event.tags)
            counts[offset] += raws.count
            for raw in raws where InsightFacts.isSurfaceable(raw: raw) { tagDays[TagParser.label(for: raw), default: []].insert(offset) }
        }
        let days = counts.enumerated().map { LoggedDay(day: $0.offset + 1, count: $0.element) }
        let logged = counts.filter { $0 > 0 }.count
        guard logged > 0 else { return (days, "Nothing logged yet this cycle.") }
        let top = tagDays.sorted { $0.value.count != $1.value.count ? $0.value.count > $1.value.count
            : ($0.value.min() ?? 0, $0.key) < ($1.value.min() ?? 0, $1.key) }.prefix(3).map(\.key)
        let often = top.isEmpty ? "" : " Most often: \(TemplateInsightWriter.listed(top))."
        return (days, "You logged on \(logged) of \(day) \(day == 1 ? "day" : "days").\(often)")
    }
}
