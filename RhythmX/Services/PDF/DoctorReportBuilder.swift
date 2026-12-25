//  DoctorReportBuilder.swift
//
//  The numbers behind the Doctor Report. Cycle and Planning read cycle data only (legacy, Cycle and Planning
//  events and blocks; menopause entries never reach a cycle statistic). Menopause mode adds the variant built
//  from `MenopauseInsights`. Skin and sexual activity are optional sections the person switches on or off in the
//  report options; they read the same events as the rest of the report (cycle data, or everything in Menopause
//  mode) and take a day's phase from `SkinStats`, so menopause entries never supply one. The builder has no UI
//  and stores nothing.

import Foundation

struct SymptomCount: Equatable, Identifiable {
    let label: String
    let count: Int
    var id: String { label }
}

/// Weekly menopause counts for the report's Menopause variant. Oldest week first, `MenopauseInsights.weeks` entries.
struct MenopauseReport: Equatable {
    let lastPeriod: Date?
    let monthsSinceLastPeriod: Int
    let hotFlashesPerWeek: [Int]
    let nightSweatsPerWeek: [Int]
    let poorSleepPerWeek: [Int]
    /// "-" when no period was ever logged.
    var monthsText: String { lastPeriod == nil ? "-" : "\(monthsSinceLastPeriod)" }
    /// Days with Flow or Spotting, oldest first: after the last period (`FlowInsights.flowDays`), or in the last
    /// 12 months when no period was logged.
    var bleedingDays: [Date] = []
    /// Days each medicine was logged over the same weeks; nil when switched off.
    var medicines: [SymptomCount]?

    static let nightSweatsLabel = "Night Sweats"
    static let poorSleepLabel = "Poor Sleep"

    var hasData: Bool {
        lastPeriod != nil || !bleedingDays.isEmpty || !(medicines ?? []).isEmpty || (hotFlashesPerWeek + nightSweatsPerWeek + poorSleepPerWeek).contains { $0 > 0 }
    }
}

/// The Skin section: per area, logged and flare days, the most logged types and colours, and the phase table
/// from `SkinStats`. A percentage needs `SkinStats.minimumCycles` cycles with skin logs and
/// `SkinStats.minimumDaysPerPhase` logged days in the phase; otherwise only counts are given.
struct SkinReport: Equatable {
    struct PhaseCount: Equatable {
        let phase: Event.EventType
        /// Days with a skin log in this phase (any area).
        let loggedDays: Int
        /// Of those, days this area flared.
        let flareDays: Int
        let percent: Int?
    }

    struct AreaSummary: Equatable, Identifiable {
        let area: SkinTag.Area
        /// Days with any skin log for this area, Clear included.
        let loggedDays: Int
        /// Days this area had a type other than Clear.
        let flareDays: Int
        /// Up to two, most flare days first.
        let topKinds: [SkinTag.Kind]
        let topColours: [SkinTag.Colour]
        /// One per phase, in `Event.EventType.allCases` order.
        let phases: [PhaseCount]
        var id: String { area.rawValue }
    }

    static let topLimit = 2

    /// Days with a skin log (legacy Other:Acne included).
    let loggedDays: Int
    let cyclesCovered: Int
    let hasPhaseData: Bool
    let areas: [AreaSummary]

    var hasData: Bool { loggedDays > 0 }
}

/// The Sexual activity section: days with `Intimacy:Sex` or `Planning:Intercourse`, each day counted once.
struct SexualActivityReport: Equatable {
    struct CycleCount: Equatable {
        let start: Date
        let days: Int
        /// The running cycle, which has no end yet.
        let isCurrent: Bool
    }

    struct PhaseDays: Equatable {
        let phase: Event.EventType
        let days: Int
    }

    let totalDays: Int
    /// The last `DoctorReport.chartCycles` cycles, oldest first. Empty in Menopause mode.
    let perCycle: [CycleCount]
    /// One per phase, in `Event.EventType.allCases` order.
    let perPhase: [PhaseDays]
    /// Days with Painful Sex and with Spotting After Sex.
    var painfulDays = 0
    var spottingAfterDays = 0

    var hasData: Bool { totalDays + painfulDays + spottingAfterDays > 0 }
}

/// One row of the cycle table: only what the person logged. The app fills in period days itself, so the
/// report never says how long a period lasted.
struct CycleRow: Equatable, Identifiable {
    let start: Date
    /// Days to the next period start; nil for the running cycle.
    let length: Int?
    /// Days with Flow in the first `FlowInsights.flowDays`, and how many were marked Heavy or Light.
    let flowDays: Int
    let heavyDays: Int
    let lightDays: Int
    /// Cycle days with Spotting, or with Flow after `FlowInsights.flowDays`.
    let otherBleeding: [Int]
    let painDays: Int
    var id: Date { start }
}

struct DoctorReport: Equatable {
    /// Report options, remembered on the export screen. All default to on.
    static let includeMedicinesKey = "doctorReportIncludeMedicines"
    static let includeSkinKey = "doctorReportIncludeSkin"
    static let includeSexualActivityKey = "doctorReportIncludeSexualActivity"

    /// Cycles outside the usual adult range are marked long or short, the same limits as "What your flow says".
    static let longCycleDays = FlowInsights.longestUsual
    static let shortCycleDays = FlowInsights.shortestUsual
    static let painLabels: Set<String> = ["Cramps", "Mild Cramping", "Pelvic Pain", "Back Pain"]
    /// Bars on the chart.
    static let chartCycles = 6
    /// Completed cycles the report needs before it shows statistics.
    static let minimumCycles = 2

    /// A menstrual day this many days or fewer after its run's start is part of the same period.
    static let sameRunDays = 7

    /// Lengths of the last `chartCycles` completed cycles, oldest first. A cycle's length is the days from its
    /// period start to the next period start; the running cycle has none.
    let cycleLengths: [Int]
    /// Period start of each cycle in `cycleLengths`, same order.
    let cycleStarts: [Date]
    /// Mean, shortest and longest of `cycleLengths`, leaving out gaps over `FlowInsights.longGap`: those may only be
    /// a period that was not logged. The chart and the table still show them.
    var averageCycle: Double? {
        typicalLengths.isEmpty ? nil : Double(typicalLengths.reduce(0, +)) / Double(typicalLengths.count)
    }
    var shortestCycle: Int? { typicalLengths.min() }
    var longestCycle: Int? { typicalLengths.max() }
    var hasLongGap: Bool { typicalLengths.count < cycleLengths.count }
    private var typicalLengths: [Int] { cycleLengths.filter { $0 <= FlowInsights.longGap } }
    /// Every period start, oldest first, including the running cycle's.
    let periodStarts: [Date]
    /// The latest period start up to today.
    let lastPeriodStart: Date?
    /// The charted cycles and then the running one, oldest first.
    let cycles: [CycleRow]
    /// Symptoms and medicines are counted from this day, the start of the first cycle in the table.
    var countsSince: Date? { cycles.first?.start }
    /// Up to six most logged Symptom tags by days, most first. Flow and Spotting are in the table instead.
    let topSymptoms: [SymptomCount]
    /// At least `minimumCycles` of the charted cycles are not a long gap, so the average never comes from one cycle.
    let hasEnoughData: Bool
    /// Indexes into `cycleLengths` whose length is over `longCycleDays`.
    let longCycleIndexes: Set<Int>
    /// Indexes into `cycleLengths` whose length is under `shortCycleDays`.
    let shortCycleIndexes: Set<Int>
    /// The Menopause variant; only built in Menopause mode.
    let menopause: MenopauseReport?
    /// Days each Medication tag was logged. nil when the person switched the section off, like the two below.
    var medicines: [SymptomCount]?
    var skin: SkinReport? = nil
    var sexualActivity: SexualActivityReport? = nil
}

enum DoctorReportBuilder {
    /// Period starts: the first day of each run of menstrual days in `events` (cycle events, archived and live),
    /// oldest first. A menstrual day continues the run when it follows the previous menstrual day, or comes
    /// within `sameRunDays` of the run's start (a spotting break, or a period split across two blocks).
    /// Blocks with no menstrual day add no start.
    static func periodStarts(in events: [Event], calendar: Calendar = .current) -> [Date] {
        let menstrualDays = Set(events
            .filter { $0.eventType == .menstrual }
            .map { calendar.startOfDay(for: $0.date) })
        func days(_ from: Date, _ to: Date) -> Int { calendar.dateComponents([.day], from: from, to: to).day ?? 0 }
        var starts: [Date] = []
        var lastMenstrual: Date?
        for day in menstrualDays.sorted() {
            defer { lastMenstrual = day }
            if let start = starts.last, let last = lastMenstrual,
               days(last, day) <= 1 || days(start, day) <= DoctorReport.sameRunDays { continue }
            starts.append(day)
        }
        return starts
    }

    static func make(events: [Event], archivedBlocks: [ArchivedDataBlock], mode: TrackingMode,
                     today: Date, calendar: Calendar = .current,
                     includeSkin: Bool = true, includeSexualActivity: Bool = true,
                     includeMedicines: Bool = true) -> DoctorReport {
        let cycleEvents = events.filter { $0.effectiveMode != .menopause }

        let cycleBlocks = archivedBlocks.filter { $0.effectiveMode != .menopause }
        let blockEvents = cycleBlocks.map { block in block.groupedEvents.flatMap { $0.events } }

        func days(_ from: Date, _ to: Date) -> Int { calendar.dateComponents([.day], from: from, to: to).day ?? 0 }
        let periodStarts = CycleHistory.periodStarts(in: blockEvents.flatMap { $0 } + cycleEvents, calendar: calendar)
        let menopauseDays = (events.filter { $0.effectiveMode == .menopause }
            + archivedBlocks.flatMap { block in
                block.groupedEvents.flatMap(\.events).filter { block.effectiveMode == .menopause || $0.effectiveMode == .menopause }
            }).map { calendar.startOfDay(for: $0.date) }

        // Completed cycles run from one period start to the next; the last start opens the running cycle,
        // which has no length yet.
        struct Completed {
            let start: Date
            let length: Int
        }
        let completed: [Completed] = zip(periodStarts, periodStarts.dropFirst()).compactMap { start, next in
            let length = days(start, next)
            guard !CycleHistory.isMenopauseStretch(from: start, to: next, menopauseDays: menopauseDays, calendar: calendar) else { return nil }
            return length > 0 ? Completed(start: start, length: length) : nil
        }

        let charted = Array(completed.suffix(DoctorReport.chartCycles))

        let todayStart = calendar.startOfDay(for: today)
        let lastPeriodStart = periodStarts.last { $0 <= todayStart }
        let logged = (blockEvents.flatMap { $0 } + cycleEvents).filter { calendar.startOfDay(for: $0.date) <= todayStart }
        var rows = charted.map { cycleRow(start: $0.start, length: $0.length, events: logged, calendar: calendar) }
        if let last = periodStarts.last, last <= todayStart {
            rows.append(cycleRow(start: last, length: nil, events: logged, calendar: calendar))
        }
        let counted = logged.filter { event in rows.first.map { event.date >= $0.start } ?? true }

        // Skin and sexual activity read what the rest of the report reads: cycle data, or everything in
        // Menopause mode. `SkinStats` takes the phase of a day from cycle data only.
        let optional: (stats: SkinStats, days: [Date: Set<String>])? = {
            guard includeSkin || includeSexualActivity else { return nil }
            let sourceEvents = mode == .menopause ? events : cycleEvents
            let sourceBlocks = mode == .menopause ? archivedBlocks : cycleBlocks
            let stats = SkinStats(events: sourceEvents, archivedBlocks: sourceBlocks, today: today, window: .all, calendar: calendar)
            let days = rawTagsByDay(sourceEvents + sourceBlocks.flatMap { $0.groupedEvents.flatMap(\.events) },
                                    today: today, calendar: calendar)
            return (stats, days)
        }()
        let skinSource = includeSkin ? optional : nil
        let sexSource = includeSexualActivity ? optional : nil

        return DoctorReport(
            cycleLengths: charted.map(\.length),
            cycleStarts: charted.map(\.start),
            periodStarts: periodStarts,
            lastPeriodStart: lastPeriodStart,
            cycles: rows,
            topSymptoms: topSymptoms(in: counted, calendar: calendar),
            hasEnoughData: charted.filter { $0.length <= FlowInsights.longGap }.count >= DoctorReport.minimumCycles,
            longCycleIndexes: Set(charted.enumerated().filter { $0.element.length > DoctorReport.longCycleDays }.map(\.offset)),
            shortCycleIndexes: Set(charted.enumerated().filter { $0.element.length < DoctorReport.shortCycleDays }.map(\.offset)),
            menopause: mode == .menopause
                ? makeMenopause(events: events + archivedBlocks.flatMap { $0.groupedEvents.flatMap(\.events) }, today: today,
                                calendar: calendar, includeMedicines: includeMedicines) : nil,
            medicines: includeMedicines ? medicines(in: counted, calendar: calendar) : nil,
            skin: skinSource.map { makeSkin(stats: $0.stats, days: $0.days) },
            sexualActivity: sexSource.map {
                makeSexualActivity(stats: $0.stats, days: $0.days, periodStarts: mode == .menopause ? [] : periodStarts)
            }
        )
    }

    /// What was logged from `start` up to the next period start, or up to today for the running cycle.
    static func cycleRow(start: Date, length: Int?, events: [Event], calendar: Calendar) -> CycleRow {
        var flow: [Int: [TagIntensity?]] = [:]
        var otherBleeding = Set<Int>(), pain = Set<Int>()
        for event in events {
            guard let offset = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: event.date)).day,
                  offset >= 0, length.map({ offset < $0 }) ?? true else { continue }
            let day = offset + 1
            for raw in TagParser.split(event.tags) {
                if raw == FlowInsights.flowTag {
                    if FlowInsights.flowDays.contains(day) {
                        flow[day, default: []].append(event.intensity(for: raw))
                    } else {
                        otherBleeding.insert(day)
                    }
                } else if raw == spottingTag {
                    otherBleeding.insert(day)
                } else if let label = symptomLabel(raw), DoctorReport.painLabels.contains(label) {
                    pain.insert(day)
                }
            }
        }
        // The highest level of a day counts, as in Apple Health.
        let levels = flow.values.map { day in day.compactMap { $0 }.max() }
        return CycleRow(start: start, length: length, flowDays: flow.count,
                        heavyDays: levels.filter { $0 == .heavy }.count, lightDays: levels.filter { $0 == .light }.count,
                        otherBleeding: otherBleeding.sorted(), painDays: pain.count)
    }

    static let spottingTag = "Symptom:Spotting"

    /// The label of a Symptom tag, or of one that was under Other before it moved to Symptom; nil otherwise.
    private static func symptomLabel(_ raw: String) -> String? {
        let parts = raw.split(separator: ":", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        let category = parts[0].trimmingCharacters(in: .whitespaces)
        let label = TagParser.label(for: raw)
        let isSymptom = category == TagCategory.symptom.rawValue
            || (category == TagCategory.other.rawValue && TagLibrary.movedFromOther.contains(label))
        return isSymptom && !label.isEmpty ? label : nil
    }

    /// Start of day to every tag logged that day, up to and including today.
    static func rawTagsByDay(_ events: [Event], today: Date, calendar: Calendar) -> [Date: Set<String>] {
        let end = calendar.startOfDay(for: today)
        var result: [Date: Set<String>] = [:]
        for event in events {
            let key = calendar.startOfDay(for: event.date)
            guard key <= end else { continue }
            let raws = TagParser.split(event.tags)
            if !raws.isEmpty { result[key, default: []].formUnion(raws) }
        }
        return result
    }

    /// Areas in `SkinStats.rows()` order (flared areas), then areas logged only as Clear, in area order.
    static func makeSkin(stats: SkinStats, days: [Date: Set<String>]) -> SkinReport {
        let skinByDay = days.compactMapValues { raws -> [SkinTag]? in
            let tags = raws.sorted().compactMap(SkinTag.parseAny)
            return tags.isEmpty ? nil : tags
        }
        let rows = stats.rows()
        let flared = rows.map(\.area)
        let clearOnly = SkinTag.Area.allCases.filter { area in
            !flared.contains(area) && skinByDay.values.contains { $0.contains { $0.area == area } }
        }

        let areas = (flared + clearOnly).map { area -> SkinReport.AreaSummary in
            let row = rows.first { $0.area == area }
            var logged = 0, flares = 0
            var kindDays: [SkinTag.Kind: Int] = [:], colourDays: [SkinTag.Colour: Int] = [:]
            for tags in skinByDay.values {
                let here = tags.filter { $0.area == area }
                guard !here.isEmpty else { continue }
                logged += 1
                let flaring = here.filter(\.isFlare)
                guard !flaring.isEmpty else { continue }
                flares += 1
                for kind in Set(flaring.flatMap(\.kinds)) where kind != .clear { kindDays[kind, default: 0] += 1 }
                for colour in Set(flaring.compactMap(\.colour)) { colourDays[colour, default: 0] += 1 }
            }
            let phases = Event.EventType.allCases.map { phase -> SkinReport.PhaseCount in
                let loggedInPhase = stats.loggedDaysByPhase[phase] ?? 0
                let flareInPhase = row?.cells.first { $0.phase == phase }?.flareDays ?? 0
                let percent = stats.hasPhaseData
                    ? SkinStats.percent(flareInPhase, of: loggedInPhase, minimum: SkinStats.minimumDaysPerPhase) : nil
                return SkinReport.PhaseCount(phase: phase, loggedDays: loggedInPhase, flareDays: flareInPhase, percent: percent)
            }
            return SkinReport.AreaSummary(area: area, loggedDays: logged, flareDays: flares,
                                          topKinds: top(kindDays, order: SkinTag.Kind.allCases),
                                          topColours: top(colourDays, order: SkinTag.Colour.allCases),
                                          phases: phases)
        }
        return SkinReport(loggedDays: stats.loggedDays, cyclesCovered: stats.cyclesCovered,
                          hasPhaseData: stats.hasPhaseData, areas: areas)
    }

    /// Most frequent first; ties keep `order`.
    private static func top<T: Hashable>(_ counts: [T: Int], order: [T]) -> [T] {
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return counts.filter { $0.value > 0 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : rank[$0.key, default: 0] < rank[$1.key, default: 0] }
            .prefix(SkinReport.topLimit)
            .map(\.key)
    }

    /// A day with `Intimacy:Sex`, `Planning:Intercourse` or both counts once. A cycle runs from one period start
    /// to the next; days before the first start belong to no cycle.
    static func makeSexualActivity(stats: SkinStats, days: [Date: Set<String>], periodStarts: [Date]) -> SexualActivityReport {
        let sexDays = days.filter { !$0.value.isDisjoint(with: SkinStats.intimacyRaws) }.map(\.key)
        let perPhase = stats.intimacyByPhase().map { SexualActivityReport.PhaseDays(phase: $0.phase, days: $0.flareDays) }
        let perCycle = periodStarts.enumerated().map { index, start -> SexualActivityReport.CycleCount in
            let next = index + 1 < periodStarts.count ? periodStarts[index + 1] : nil
            let count = sexDays.filter { day in day >= start && next.map { day < $0 } ?? true }.count
            return SexualActivityReport.CycleCount(start: start, days: count, isCurrent: next == nil)
        }
        return SexualActivityReport(totalDays: sexDays.count,
                                    perCycle: Array(perCycle.suffix(DoctorReport.chartCycles)),
                                    perPhase: perPhase,
                                    painfulDays: days.values.filter { $0.contains("Intimacy:Painful Sex") }.count,
                                    spottingAfterDays: days.values.filter { $0.contains("Intimacy:Spotting After Sex") }.count)
    }

    /// Days each Symptom tag was logged, most first, then by label. Flow and Spotting are bleeding, not symptoms.
    static func topSymptoms(in events: [Event], limit: Int = 6, calendar: Calendar = .current) -> [SymptomCount] {
        dayCounts(in: events, limit: limit, calendar: calendar) { raw in
            raw == FlowInsights.flowTag || raw == spottingTag ? nil : symptomLabel(raw)
        }
    }

    /// Days each Medication tag was logged, most first, then by label.
    static func medicines(in events: [Event], calendar: Calendar = .current) -> [SymptomCount] {
        dayCounts(in: events, limit: .max, calendar: calendar) { raw in
            raw.hasPrefix(TagCategory.medication.rawValue + ":") ? TagParser.label(for: raw) : nil
        }
    }

    private static func dayCounts(in events: [Event], limit: Int, calendar: Calendar,
                                  label: (String) -> String?) -> [SymptomCount] {
        var days: [String: Set<Date>] = [:]
        for event in events {
            for name in TagParser.split(event.tags).compactMap(label) {
                days[name, default: []].insert(calendar.startOfDay(for: event.date))
            }
        }
        return days
            .map { SymptomCount(label: $0.key, count: $0.value.count) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.label < $1.label }
            .prefix(limit)
            .map { $0 }
    }

    /// The Menopause variant. The hot flash weeks come from `MenopauseInsights`;
    /// night sweats, poor sleep and medicines use the same rolling weeks. `events` includes archived ones.
    static func makeMenopause(events: [Event], today: Date, calendar: Calendar = .current,
                              includeMedicines: Bool = true) -> MenopauseReport {
        // Merging an old backup can leave an archived event live as well.
        var seen = Set<String>()
        let events = events.filter { seen.insert($0.id).inserted }
        let todayStart = calendar.startOfDay(for: today)
        let yearAgo = calendar.date(byAdding: .month, value: -MenopauseInsights.monthsGoal, to: todayStart) ?? todayStart
        let weeksAgo = calendar.date(byAdding: .day, value: 1 - 7 * MenopauseInsights.weeks, to: todayStart) ?? todayStart
        let insights = MenopauseInsights.make(events: events, today: today, calendar: calendar)
        let bleedingAfter = insights.lastPeriod.flatMap {
            calendar.date(byAdding: .day, value: FlowInsights.flowDays.upperBound - 1, to: $0)
        } ?? yearAgo
        let bleeding = events.filter { event in
            let day = calendar.startOfDay(for: event.date)
            return day > bleedingAfter && day <= todayStart
                && !Set(TagParser.split(event.tags)).isDisjoint(with: [FlowInsights.flowTag, spottingTag])
        }
        let recent = events.filter { (weeksAgo...todayStart).contains(calendar.startOfDay(for: $0.date)) }
        return MenopauseReport(
            lastPeriod: insights.lastPeriod,
            monthsSinceLastPeriod: insights.monthsSinceLastPeriod,
            hotFlashesPerWeek: insights.hotFlashesPerWeek,
            nightSweatsPerWeek: weeklyCounts(of: MenopauseReport.nightSweatsLabel, in: events, today: today, calendar: calendar),
            poorSleepPerWeek: weeklyCounts(of: MenopauseReport.poorSleepLabel, in: events, today: today, calendar: calendar),
            bleedingDays: Set(bleeding.map { calendar.startOfDay(for: $0.date) }).sorted(),
            medicines: includeMedicines ? medicines(in: recent, calendar: calendar) : nil
        )
    }

    /// Occurrences of a tag label (any category) in each of the last `MenopauseInsights.weeks` rolling weeks, oldest first.
    static func weeklyCounts(of label: String, in events: [Event], today: Date, calendar: Calendar) -> [Int] {
        let weeks = MenopauseInsights.weeks
        let todayStart = calendar.startOfDay(for: today)
        var perWeek = Array(repeating: 0, count: weeks)
        for event in events {
            let day = calendar.startOfDay(for: event.date)
            guard let daysAgo = calendar.dateComponents([.day], from: day, to: todayStart).day, daysAgo >= 0 else { continue }
            let week = daysAgo / 7
            guard week < weeks else { continue }
            for raw in TagParser.split(event.tags) where TagParser.label(for: raw) == label {
                perWeek[weeks - 1 - week] += 1
            }
        }
        return perWeek
    }
}
