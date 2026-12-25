//  NoteStore.swift

import Foundation

/// Her calendar notes, kept in the app group apart from cycle events: Log Period and the Past cycles never
/// touch them.
@MainActor
final class NoteStore: ObservableObject {
    @Published private(set) var notes: [DayNote]
    /// The day she tapped Add note on before the paywall opened. Kept here, not in the view: a purchase can
    /// rebuild the Calendar tab. Never stored.
    @Published var pendingDay: Date?
    /// Set once the paywall has closed with Plus on: the Calendar opens the note sheet on this day and clears it.
    @Published var dayToOpen: Date?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = AppGroup.defaults) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: PersistenceKeys.notes) else {
            notes = []
            return
        }
        if let stored = try? JSONDecoder().decode([DayNote].self, from: data) {
            notes = stored
        } else {
            // Kept aside, so the next save does not erase what a later version may still read.
            defaults.set(data, forKey: PersistenceKeys.notes + ".unreadable")
            notes = []
        }
    }

    /// The day's notes, oldest first.
    func notes(on date: Date) -> [DayNote] {
        let day = FertileWindow.dayKey(date)
        return notes.filter { $0.day == day }.sorted { $0.createdAt < $1.createdAt }
    }

    /// Adds the note, or replaces the one with its id. A note without text is not saved.
    func save(_ note: DayNote) {
        var note = note
        note.text = DayNote.cleaned(note.text)
        guard !note.text.isEmpty else { return }
        if let index = notes.firstIndex(where: { $0.id == note.id }) {
            notes[index] = note
        } else {
            notes.append(note)
        }
        store()
    }

    func delete(_ note: DayNote) {
        notes.removeAll { $0.id == note.id }
        store()
    }

    /// Adds the notes that are not here yet; one already here stays as it is. Returns how many were added.
    func merge(_ incoming: [DayNote]) -> Int {
        var known = Set(notes.map(\.id))
        let new = incoming.filter { known.insert($0.id).inserted }
        guard !new.isEmpty else { return 0 }
        notes += new
        store()
        return new.count
    }

    func replaceAll(_ notes: [DayNote]) {
        self.notes = notes
        store()
    }

    /// The paywall is gone from the screen. Without a purchase the tapped day is forgotten.
    func paywallClosed(isPlus: Bool) {
        guard let day = pendingDay else { return }
        pendingDay = nil
        if isPlus { dayToOpen = day }
    }

    private func store() {
        guard let data = try? JSONEncoder().encode(notes) else { return }
        defaults.set(data, forKey: PersistenceKeys.notes)
    }
}
