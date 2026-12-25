import XCTest
@testable import RhythmX

/// The Plus gate around notes: the paywall comes after the tap, and the tapped day is kept through it.
@MainActor
final class NoteSheetTests: XCTestCase {
    private let suite = "NoteSheetTests"
    private let day = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 23))!

    override func tearDown() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testTheSheetOpensAfterAPurchase() {
        let store = NoteStore(defaults: UserDefaults(suiteName: suite)!)
        store.pendingDay = day
        XCTAssertNil(store.dayToOpen, "not while the paywall is up")
        store.paywallClosed(isPlus: true)
        XCTAssertEqual(store.dayToOpen, day)
        XCTAssertNil(store.pendingDay)
    }

    func testClosingThePaywallWithoutPlusForgetsTheDay() {
        let store = NoteStore(defaults: UserDefaults(suiteName: suite)!)
        store.pendingDay = day
        store.paywallClosed(isPlus: false)
        XCTAssertNil(store.dayToOpen)
        store.paywallClosed(isPlus: true)
        XCTAssertNil(store.dayToOpen, "a later purchase from Settings opens nothing")
    }

    func testWithoutPlusANoteIsReadOnly() {
        XCTAssertEqual(NoteAccess.make(isPlus: false), .readOnly)
        XCTAssertEqual(NoteAccess.make(isPlus: true), .edit)
    }
}
