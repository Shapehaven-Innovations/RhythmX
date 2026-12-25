import XCTest
@testable import RhythmX

/// Notes on calendar days: their own store, one day each, whatever the time zone.
@MainActor
final class NoteStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "NoteStoreTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func note(_ text: String, on day: Date, created: TimeInterval = 0) -> DayNote {
        DayNote(on: day, text: text, createdAt: Date(timeIntervalSinceReferenceDate: created))
    }

    func testANoteStaysOnItsDayInAnotherTimeZone() throws {
        let home = calendar("America/Los_Angeles"), away = calendar("Asia/Tokyo")
        let note = DayNote(on: date(2027, 1, 23, home), text: "Beach trip", calendar: home)
        let there = try XCTUnwrap(note.date(calendar: away))
        XCTAssertEqual(away.dateComponents([.year, .month, .day], from: there), DateComponents(year: 2027, month: 1, day: 23))
    }

    func testSaveAddsThenUpdatesById() {
        let store = NoteStore(defaults: defaults)
        var trip = note("Beach trip", on: date(2027, 1, 23))
        store.save(trip)
        trip.text = "  Ski trip \n"
        trip.sticker = .wave
        store.save(trip)
        XCTAssertEqual(store.notes.map(\.text), ["Ski trip"])
        XCTAssertEqual(store.notes.first?.sticker, .wave)
        store.delete(trip)
        XCTAssertTrue(store.notes.isEmpty)
    }

    func testNotesOnADayAreOldestFirst() {
        let store = NoteStore(defaults: defaults)
        let day = date(2027, 1, 23)
        store.save(note("Second", on: day, created: 20))
        store.save(note("First", on: day, created: 10))
        store.save(note("Other day", on: date(2027, 1, 24)))
        XCTAssertEqual(store.notes(on: day).map(\.text), ["First", "Second"])
    }

    func testNotesSurviveANewStore() {
        let trip = note("Beach trip", on: date(2027, 1, 23))
        NoteStore(defaults: defaults).save(trip)
        XCTAssertEqual(NoteStore(defaults: defaults).notes, [trip])
    }

    func testCleanedTrimsAndLimits() {
        XCTAssertEqual(DayNote.cleaned(String(repeating: "a", count: 250)).count, 200)
        XCTAssertEqual(DayNote.cleaned("  \n "), "")
        let store = NoteStore(defaults: defaults)
        store.save(note("  \n ", on: date(2027, 1, 23)))
        XCTAssertTrue(store.notes.isEmpty)
    }

    func testUnreadableNotesAreSetAside() {
        let garbage = Data("not notes".utf8)
        defaults.set(garbage, forKey: PersistenceKeys.notes)
        let store = NoteStore(defaults: defaults)
        XCTAssertTrue(store.notes.isEmpty)
        store.save(note("Beach trip", on: date(2027, 1, 23)))
        XCTAssertEqual(defaults.data(forKey: PersistenceKeys.notes + ".unreadable"), garbage)
        XCTAssertEqual(NoteStore(defaults: defaults).notes.count, 1)
    }

    func testUnknownStickerReadsAsNone() throws {
        var trip = note("Beach trip", on: date(2027, 1, 23))
        trip.sticker = .wave
        let json = try XCTUnwrap(String(bytes: try JSONEncoder().encode(trip), encoding: .utf8))
            .replacingOccurrences(of: "\"wave\"", with: "\"comet\"")
        let read = try JSONDecoder().decode(DayNote.self, from: Data(json.utf8))
        XCTAssertNil(read.sticker)
        XCTAssertEqual(read.text, "Beach trip")
    }

    func testMergeAddsMissingAndKeepsTheOnesHere() {
        let store = NoteStore(defaults: defaults)
        let here = note("Here", on: date(2027, 1, 23))
        store.save(here)
        var changed = here
        changed.text = "From the file"
        XCTAssertEqual(store.merge([changed, note("New", on: date(2027, 1, 24))]), 1)
        XCTAssertEqual(Set(store.notes.map(\.text)), ["Here", "New"])
        store.replaceAll([changed])
        XCTAssertEqual(store.notes, [changed])
    }

    func testCanAddUpToOneYearAhead() {
        let calendar = calendar("America/Los_Angeles")
        let today = date(2026, 12, 25, calendar)
        XCTAssertTrue(DayNote.canAdd(on: calendar.date(byAdding: .day, value: -400, to: today)!, today: today, calendar: calendar))
        XCTAssertTrue(DayNote.canAdd(on: date(2027, 12, 25, calendar), today: today, calendar: calendar))
        XCTAssertFalse(DayNote.canAdd(on: date(2027, 12, 26, calendar), today: today, calendar: calendar))
    }
}
