//
//  EventStore.swift
//

import Combine
import Foundation
import SwiftUI

@MainActor
class EventStore: ObservableObject {
    @Published var events = [Event]()
    @Published var preview: Bool
    @Published var changedEvent: Event?
    @Published var movedEvent: Event?
    
    // Key for storing current events in UserDefaults
    private let eventsKey = PersistenceKeys.events

    // MARK: - NEW: For immediate calendar reload
    @Published var shouldReloadAll: Bool = false
    @Published var persistenceError: String? = nil

    /// Fires each time a tag is logged in the app (`logTag`), never for a restore or a widget write.
    let tagLogged = PassthroughSubject<Void, Never>()

    /// The running cycle's estimate before any ovulation test; nil when none is stored (`currentEstimate`).
    private(set) var runningEstimate: RunningCycleEstimate? {
        didSet { if runningEstimate != oldValue { RunningCycleEstimate.save(runningEstimate) } }
    }

    init(preview: Bool = false) {
        self.preview = preview
        fetchEvents()
    }

    /// Load from UserDefaults (or provide empty if in preview)
    func fetchEvents() {
        if preview {
            events = []
        } else {
            loadFromUserDefaults()
        }
    }

    // MARK: - Mode filters
    /// Events that take part in cycle statistics, prediction, the fertile window, widgets and export.
    /// Legacy (nil mode) and Planning events count as cycle data; Menopause events never do.
    var cycleEvents: [Event] { events.filter { $0.effectiveMode != .menopause } }

    var menopauseEvents: [Event] { events.filter { $0.effectiveMode == .menopause } }

    // MARK: - CRUD
    func add(_ newEvent: Event) {
        events.append(newEvent)
        changedEvent = newEvent
        saveToUserDefaults()
    }

    func delete(_ event: Event) {
        if let idx = events.firstIndex(where: { $0.id == event.id }) {
            let before = events
            changedEvent = events.remove(at: idx)
            keepEstimate(afterDeletingFrom: before)
            followTest(since: before)
            saveToUserDefaults()
        }
    }

    /// Replaces the event with the same id. Levels for tags no longer in `tags` are dropped.
    func update(_ event: Event) {
        if let idx = events.firstIndex(where: { $0.id == event.id }) {
            var event = event
            event.pruneIntensities()
            let before = events
            movedEvent = events[idx]
            events[idx] = event
            followTest(since: before)
            changedEvent = event
            saveToUserDefaults()
        }
    }

    /// Saves the tags typed for several days (event id to tags) as one change. One by one, clearing an ovulation test
    /// on the first day could drop a later day before its own tags were saved.
    func setTags(_ edits: [String: String]) {
        let before = events
        events = events.map { event in
            guard let tags = edits[event.id] else { return event }
            var event = event
            event.tags = tags
            event.pruneIntensities()
            return event
        }
        followTest(since: before)
        saveToUserDefaults()
    }

    // MARK: - Generate cycle events
    /// Replaces the cycle events with a freshly generated cycle. Menopause entries are kept: they belong
    /// to no cycle, and the Menopause archive prompt promises that the last week stays.
    func generateCycleEvents(startDate: Date, cycleLength: Int = 28) {
        // The length was picked on the sheet.
        runningEstimate = RunningCycleEstimate(start: startDate.startOfDay, length: cycleLength, isChosen: true)
        events = menopauseEvents + CycleGenerator.events(startDate: startDate, cycleLength: cycleLength)
        // Save after generation
        saveToUserDefaults()
        // IMPORTANT: Do NOT flip `shouldReloadAll` here yet.
        // We want it to reload only after user taps "OK" in the alert.
    }

    // Optional: fetch historical events
    func fetchHistoricalEvents(for range: TimeInterval) -> [Event] {
        let startDate = Date().addingTimeInterval(-range)
        return events.filter { $0.date >= startDate }
    }

    // MARK: - Clear All Events
    /// Public helper that removes all events and immediately saves to UserDefaults.
    func clearAllEvents() {
        runningEstimate = nil
        events.removeAll()
        saveToUserDefaults()
        // Also do NOT flip `shouldReloadAll` here; wait for "OK" in the alert.
    }

    /// Puts a running cycle saved by an earlier version, or read from an older backup, in today's phase layout
    /// (`CycleGenerator.rephased`), or in the one its ovulation test gives it. Saves only when a day changed.
    func rephaseRunningCycle() {
        let rephased: [Event]
        if storedEstimate != nil || RunningCycleEstimate.testOffset(in: events) != nil, let estimate = currentEstimate {
            rephased = RunningCycleEstimate.apply(events: events, estimate: estimate)
        } else {
            rephased = CycleGenerator.rephased(events)
        }
        defer {
            // Kept now, before a test: one logged from the widget while the app is closed then finds it.
            if storedEstimate == nil, RunningCycleEstimate.testOffset(in: events) == nil {
                RunningCycleEstimate.derived(from: events).map { runningEstimate = $0 }
            }
        }
        guard rephased.map(\.id) != events.map(\.id)
                || zip(rephased, events).contains(where: { $0.eventType != $1.eventType || $0.note != $1.note }) else { return }
        events = rephased
        saveToUserDefaults()
    }

    // MARK: - Estimate of the running cycle
    /// The stored estimate, when it belongs to the running cycle.
    private var storedEstimate: RunningCycleEstimate? {
        guard let runningEstimate, let start = RunningCycleEstimate.layout(of: events)?.start,
              start == runningEstimate.start.startOfDay else { return nil }
        return runningEstimate
    }

    /// The running cycle's estimate, read from its days when none is stored.
    var currentEstimate: RunningCycleEstimate? { storedEstimate ?? RunningCycleEstimate.derived(from: events) }

    /// The running cycle's length when she set it herself.
    var chosenLength: Int? { storedEstimate.flatMap { $0.isChosen ? $0.length : nil } }

    /// A deleted first day moves the start and leaves the end; a deleted last day gives the cycle a new length, unless
    /// an ovulation test sets where it ends.
    private func keepEstimate(afterDeletingFrom before: [Event]) {
        guard var estimate = runningEstimate, let old = RunningCycleEstimate.layout(of: before),
              old.start == estimate.start.startOfDay, let new = RunningCycleEstimate.layout(of: events) else { return }
        let moved = Calendar.current.dateComponents([.day], from: old.start, to: new.start).day ?? 0
        estimate = RunningCycleEstimate(start: new.start, length: estimate.length - moved, isChosen: estimate.isChosen)
        let endMoved = new.length + moved != old.length
        if endMoved, estimate.isChosen || RunningCycleEstimate.testOffset(in: before) == nil { estimate.length = new.length }
        runningEstimate = estimate
    }

    /// Lays the running cycle out again when a change since `before` logged, moved or removed the ovulation test that
    /// places it. The caller saves. Returns whether the test changed.
    @discardableResult
    private func followTest(since before: [Event]) -> Bool {
        guard RunningCycleEstimate.testOffset(in: before) != RunningCycleEstimate.testOffset(in: events) else { return false }
        guard let estimate = storedEstimate ?? RunningCycleEstimate.derived(from: before) else { return true }
        runningEstimate = estimate
        events = RunningCycleEstimate.apply(events: events, estimate: estimate)
        return true
    }

    /// After a merge: the file's estimate for the same running cycle, unless she chose the length on this phone. Between
    /// two estimates the longer one stays. A file without one (an earlier version) counts by the merged days; with a
    /// test in them their length says nothing about the estimate, and the phone's stays.
    func adoptEstimate(_ estimate: RunningCycleEstimate?) {
        let merged = RunningCycleEstimate.derived(from: events).flatMap { $0.isChosen ? nil : $0 }
        guard let estimate = estimate ?? merged,
              RunningCycleEstimate.layout(of: events)?.start == estimate.start.startOfDay else { return }
        if let own = storedEstimate, own.isChosen || (!estimate.isChosen && own.length >= estimate.length) { return }
        runningEstimate = estimate
    }

    // MARK: - Restore
    /// Replaces every event in one assignment, then saves once. With `estimate`, the new running cycle's, a test kept
    /// in it counts right away.
    func replaceAll(_ newEvents: [Event], estimate: RunningCycleEstimate? = nil) {
        runningEstimate = estimate
        events = estimate.map { RunningCycleEstimate.apply(events: newEvents, estimate: $0) } ?? newEvents
        saveToUserDefaults()
    }

    struct MergeCounts: Equatable {
        /// Events that were not on the phone and were appended.
        var added: Int
        /// Events already on the phone (same id, or same day, type and mode) whose tags gained what the file had,
        /// or whose tag intensity rose to the file's higher level.
        var updated: Int
    }

    /// Adds incoming events that are new. An incoming event whose id already exists, or that falls on the same
    /// start-of-day with the same `eventType` and effective mode as an event already present
    /// (after the period, in the same running cycle, on the same day in any phase) is not added;
    /// instead its tags are merged into that event (`unionTags`), so a restore never drops a tag that was
    /// logged on only one side. Tag intensities are merged too, keeping the higher level for a tag on both
    /// sides. The phone's event otherwise stays as it is (date, note, id).
    @discardableResult
    func merge(_ incoming: [Event]) -> MergeCounts {
        let calendar = Calendar.current
        func key(_ event: Event) -> DayType {
            DayType(day: calendar.startOfDay(for: event.date), type: event.eventType, mode: event.effectiveMode)
        }
        var merged = events
        var indexByID: [String: Int] = [:]
        var indexByDayType: [DayType: Int] = [:]
        for (index, event) in merged.enumerated() {
            indexByID[event.id] = index
            if indexByDayType[key(event)] == nil { indexByDayType[key(event)] = index }
        }
        // The same running cycle on both sides: a day after the period is one day even when the two versions that
        // saved it gave it different phases (`CycleGenerator.rephased`).
        func periodStart(_ events: [Event]) -> Date? {
            events.filter { $0.eventType == .menstrual && $0.effectiveMode != .menopause }.map { calendar.startOfDay(for: $0.date) }.min()
        }
        var indexByDay: [DayMode: Int] = [:]
        if let start = periodStart(events), start == periodStart(incoming) {
            for (index, event) in merged.enumerated() where event.eventType != .menstrual && event.effectiveMode != .menopause {
                indexByDay[DayMode(day: calendar.startOfDay(for: event.date), mode: event.effectiveMode)] = index
            }
        }
        func sameDay(_ event: Event) -> Int? {
            guard event.eventType != .menstrual, event.effectiveMode != .menopause else { return nil }
            return indexByDay[DayMode(day: calendar.startOfDay(for: event.date), mode: event.effectiveMode)]
        }
        var added = 0
        var updatedIndices = Set<Int>()
        for event in incoming {
            if let index = indexByID[event.id] ?? indexByDayType[key(event)] ?? sameDay(event) {
                if let unioned = Self.unionTags(merged[index].tags, adding: event.tags) {
                    merged[index].tags = unioned
                    updatedIndices.insert(index)
                }
                if Self.mergeIntensity(into: &merged[index], from: event) {
                    updatedIndices.insert(index)
                }
                continue
            }
            indexByID[event.id] = merged.count
            indexByDayType[key(event)] = merged.count
            merged.append(event)
            added += 1
        }
        let counts = MergeCounts(added: added, updated: updatedIndices.count)
        guard added > 0 || !updatedIndices.isEmpty else { return counts }
        events = merged
        saveToUserDefaults()
        return counts
    }

    /// `existing` plus whatever `incoming` has that it lacks, in the stored "a, b, c" form; nil when nothing is
    /// missing. A one-per-day tag is never doubled. A repeatable tag ("Hot Flashes") keeps the higher of the two
    /// counts (multiset union), so merging the same file twice does not inflate it.
    nonisolated static func unionTags(_ existing: String, adding incoming: String) -> String? {
        var result = TagParser.split(existing)
        let before = result.count
        var have: [String: Int] = [:]
        for raw in result { have[raw, default: 0] += 1 }
        var seen: [String: Int] = [:]
        for raw in TagParser.split(incoming) {
            seen[raw, default: 0] += 1
            let wanted = TagLibrary.isRepeatable(raw: raw) ? seen[raw, default: 0] : 1
            if have[raw, default: 0] < wanted {
                result.append(raw)
                have[raw, default: 0] += 1
            }
        }
        return result.count > before ? result.joined(separator: ", ") : nil
    }

    /// Adds `source`'s levels to `target` for tags `target` now holds, keeping the higher level.
    /// Returns whether a level changed.
    @discardableResult
    static func mergeIntensity(into target: inout Event, from source: Event) -> Bool {
        let present = Set(TagParser.split(target.tags))
        let incoming = source.tagIntensity?.filter { present.contains($0.key) }
        let merged = Event.mergedIntensity(target.tagIntensity, incoming)
        guard merged != target.tagIntensity else { return false }
        target.tagIntensity = merged
        return true
    }

    private struct DayMode: Hashable {
        let day: Date
        let mode: TrackingMode
    }

    private struct DayType: Hashable {
        let day: Date
        let type: Event.EventType
        let mode: TrackingMode
    }

    // MARK: - Tags
    /// The one event a tag logged on `date` attaches to, always of the same kind as `mode`.
    /// Menopause uses that day's menopause event and, with none, creates and stores a carrier event,
    /// since it has no generated cycle days. Cycle and Planning share cycle events (one in the same
    /// mode first, then any other non-menopause event). On a late day (`Event.isLateDay`: the period is late,
    /// after the last generated day, within the cap and not after `today`) with no event, they create and store
    /// a luteal late-day carrier (`Event.lateCarrier`); otherwise they return nil when the day has none.
    /// A menopause tag never lands on a cycle event; a cycle tag never lands on a menopause carrier.
    @discardableResult
    func eventForLogging(on date: Date, mode: TrackingMode, today: Date = Date()) -> Event? {
        let sameDay = events.filter { $0.date.startOfDay == date.startOfDay }
        if mode == .menopause {
            if let existing = sameDay.first(where: { $0.effectiveMode == .menopause }) { return existing }
            let carrier = Event(eventType: .follicular, date: date, note: "", mode: .menopause)
            add(carrier)
            return carrier
        }
        if let existing = sameDay.first(where: { $0.effectiveMode == mode })
            ?? sameDay.first(where: { $0.effectiveMode != .menopause }) {
            return existing
        }
        guard Event.isLateDay(date, events: events, today: today) else { return nil }
        let carrier = Event.lateCarrier(on: date, mode: mode)
        add(carrier)
        return carrier
    }

    /// True when `raw` is already on any event that day. Repeatable tags are never duplicates.
    func isDuplicateTag(_ raw: String, on date: Date) -> Bool {
        guard !TagLibrary.isRepeatable(raw: raw) else { return false }
        let target = date.startOfDay
        let equivalents = TagLibrary.equivalent(raw)
        return events.contains { event in
            event.date.startOfDay == target && !equivalents.isDisjoint(with: TagParser.split(event.tags))
        }
    }

    /// Logs a skin tag for that day. Any earlier `Skin:` tag for the same area on that day is cleared first,
    /// so an area holds one entry per day. Other areas and the legacy `Other:Acne` tag are never touched.
    @discardableResult
    func logSkinTag(_ tag: SkinTag, on date: Date, mode: TrackingMode) -> Bool {
        let day = date.startOfDay
        let stale = events.filter { $0.date.startOfDay == day }
            .flatMap { TagParser.split($0.tags) }
            .filter { SkinTag.parse($0)?.area == tag.area }
        for raw in Set(stale) { clearTag(raw, on: date) }
        return logTag(tag.raw, on: date, mode: mode)
    }

    /// Appends `raw` to the one event `eventForLogging` picks, creating a Menopause carrier when needed,
    /// so a tag is counted once however many events share the day. `intensity` is stored beside the tag.
    /// A one-per-day tag already logged that day is a duplicate, except that logging it again at a different
    /// level (or with no level, which turns a stored level off) changes the stored level on the event that holds
    /// the tag instead. A repeatable tag is appended
    /// again and keeps the higher of its levels.
    /// Returns false, and changes nothing, when the tag is a duplicate or there is no event to hold it.
    @discardableResult
    func logTag(_ raw: String, on date: Date, mode: TrackingMode, intensity: TagIntensity? = nil) -> Bool {
        if isDuplicateTag(raw, on: date) {
            // Logging it again with no level turns a stored level off; the tag itself stays.
            // The stored string may be an equivalent one ("Other:Poor Sleep" for "Symptom:Poor Sleep").
            let equivalents = TagLibrary.equivalent(raw)
            for var holder in events where holder.date.startOfDay == date.startOfDay {
                guard let stored = TagParser.split(holder.tags).first(where: equivalents.contains) else { continue }
                guard holder.intensity(for: stored) != intensity else { return false }
                holder.setIntensity(intensity, for: stored)
                update(holder)
                tagLogged.send()
                return true
            }
            return false
        }
        // One basal level per day: a new one replaces the stored one.
        if TagFormLogic.isBasalLevel(TagFormLogic.pick(fromRaw: raw)) {
            for value in TagLibrary.tags[.basalTemp] ?? [] { clearTag("\(TagCategory.basalTemp.rawValue):\(value)", on: date) }
        }
        // Re-read the picked event from `events`: creating a carrier saves, and that save may have folded in
        // tags the widget wrote meanwhile (`foldInExternalWrites`), which the returned copy would not carry.
        guard let picked = eventForLogging(on: date, mode: mode),
              var target = events.first(where: { $0.id == picked.id }) else { return false }
        target.tags = target.tags.isEmpty ? raw : target.tags + ", \(raw)"
        if let intensity {
            let level = max(intensity, target.intensity(for: raw) ?? intensity)
            target.setIntensity(level, for: raw)
        }
        update(target)
        tagLogged.send()
        return true
    }

    /// Clears `raw` from that day: every occurrence on every event of the day, with its level.
    /// Returns false, and changes nothing, when the day does not hold the tag.
    @discardableResult
    func clearTag(_ raw: String, on date: Date) -> Bool {
        let day = date.startOfDay
        let holders = events.filter { $0.date.startOfDay == day && TagParser.split($0.tags).contains(raw) }
        for holder in holders {
            // Read again: clearing an ovulation test lays the cycle out again.
            guard var event = events.first(where: { $0.id == holder.id }) else { continue }
            event.tags = TagParser.removing(raw, from: event.tags)
            event.setIntensity(nil, for: raw)
            update(event)
        }
        return !holders.isEmpty
    }

    /// Remove one raw tag from every event in a phase.
    func removeTag(_ raw: String, in phase: Event.EventType) {
        for event in events where event.eventType == phase {
            guard TagParser.split(event.tags).contains(raw) else { continue }
            let newTags = TagParser.removing(raw, from: event.tags)
            if newTags != event.tags, var updated = events.first(where: { $0.id == event.id }) {
                updated.tags = newTags
                update(updated)
            }
        }
    }

    // MARK: - Persistence
    /// The bytes last read from or written to the shared store, so `reloadFromDiskIfChanged` can tell a write
    /// made by another process (the Quick Log widget) from this store's own.
    private var lastSyncedData: Data?

    private func saveToUserDefaults() {
        foldInExternalWrites()
        do {
            let data = try JSONEncoder().encode(events)
            AppGroup.defaults.set(data, forKey: eventsKey)
            lastSyncedData = data
            AppGroup.reloadWidgets()
        } catch {
            print("Error encoding events: \(error)")
        }
    }

    /// Folds a write made by another process since this store last read or wrote the shared store (a tag
    /// logged from the Quick Log widget while the app was not active, with no scene activation in between)
    /// into memory before a save, so the save cannot overwrite it. Tags are unioned by event id (`unionTags`,
    /// so a one-per-day tag is never doubled). An event this store has never seen (a Menopause carrier the
    /// widget made) joins this store's event for the same day, type and mode, or is appended. An event this
    /// store deleted since its last sync stays deleted. Nothing happens when the bytes are unchanged or
    /// cannot be read.
    private func foldInExternalWrites() {
        guard !preview, let disk = AppGroup.defaults.data(forKey: eventsKey), disk != lastSyncedData,
              let external = try? JSONDecoder().decode([Event].self, from: disk) else { return }
        let synced = lastSyncedData.flatMap { try? JSONDecoder().decode([Event].self, from: $0) } ?? []
        let seenBefore = Set(synced.map(\.id))
        let calendar = Calendar.current
        func key(_ event: Event) -> DayType {
            DayType(day: calendar.startOfDay(for: event.date), type: event.eventType, mode: event.effectiveMode)
        }
        var merged = events
        var indexByID: [String: Int] = [:]
        var indexByDayType: [DayType: Int] = [:]
        for (index, event) in merged.enumerated() {
            indexByID[event.id] = index
            if indexByDayType[key(event)] == nil { indexByDayType[key(event)] = index }
        }
        var changed = false
        for event in external {
            let target: Int?
            if let index = indexByID[event.id] {
                target = index
            } else if seenBefore.contains(event.id) {
                continue   // this store deleted it since its last sync; the delete stands
            } else {
                target = indexByDayType[key(event)]
            }
            if let target {
                let before = Set(TagParser.split(merged[target].tags))
                if let unioned = Self.unionTags(merged[target].tags, adding: event.tags) {
                    merged[target].tags = unioned
                    changed = true
                }
                // Only levels for tags the external write added: a level this store changed since its last
                // sync is newer than the one on disk. (The widget never writes levels.)
                if let external = event.tagIntensity?.filter({ !before.contains($0.key) }), !external.isEmpty {
                    var copy = event
                    copy.tagIntensity = external
                    if Self.mergeIntensity(into: &merged[target], from: copy) { changed = true }
                }
            } else {
                indexByID[event.id] = merged.count
                indexByDayType[key(event)] = merged.count
                merged.append(event)
                changed = true
            }
        }
        if changed { events = merged }
    }

    private func loadFromUserDefaults() {
        guard let data = AppGroup.defaults.data(forKey: eventsKey) else {
            return
        }
        do {
            let decoded = try JSONDecoder().decode([Event].self, from: data)
            self.events = decoded
            lastSyncedData = data
            runningEstimate = RunningCycleEstimate.load()
            rephaseRunningCycle()
        } catch {
            persistenceError = "Could not load your events. Your data may be corrupted."
        }
    }

    /// Picks up a change written to the shared store while the app was not in front (a tag logged from the
    /// Quick Log widget), so the next save does not overwrite it. Does nothing when the bytes are unchanged
    /// or cannot be read.
    func reloadFromDiskIfChanged() {
        guard !preview, let data = AppGroup.defaults.data(forKey: eventsKey), data != lastSyncedData,
              let decoded = try? JSONDecoder().decode([Event].self, from: data) else { return }
        let before = events
        events = decoded
        lastSyncedData = data
        // The widget can log an ovulation test.
        if followTest(since: before) { saveToUserDefaults() }
    }

    // MARK: - NEW: Force calendar to reload all icons
    func reloadCalendarIcons() {
        shouldReloadAll.toggle()
    }
}

