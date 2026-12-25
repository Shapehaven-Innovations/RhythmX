import UserNotifications
import XCTest
@testable import RhythmX

/// The reminder the day before a note.
@MainActor
final class NoteReminderTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute))!
    }

    private func note(_ text: String, on day: Date, reminds: Bool = true) -> DayNote {
        DayNote(on: day, text: text, remindsDayBefore: reminds, calendar: calendar)
    }

    private func requests(_ notes: [DayNote], now: Date, discreet: Bool = false) -> [UNNotificationRequest] {
        NotificationScheduler.noteRequests(notes: notes, now: now, calendar: calendar, discreet: discreet)
    }

    func testFiresTheDayBeforeAtEight() throws {
        let trip = note("Beach trip", on: date(1, 23))
        let all = requests([trip, note("Quiet", on: date(1, 23), reminds: false)], now: date(1, 10))
        XCTAssertEqual(all.count, 1)
        let request = try XCTUnwrap(all.first)
        XCTAssertEqual(request.identifier, "rhythmx.note.\(trip.id.uuidString)")
        XCTAssertEqual(request.content.title, "Tomorrow")
        XCTAssertEqual(request.content.body, "Beach trip")
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(calendar.date(from: trigger.dateComponents), date(1, 22, 8))
    }

    func testLockScreenPrivacyHidesTheNote() throws {
        let request = try XCTUnwrap(requests([note("Beach trip", on: date(1, 23))], now: date(1, 10), discreet: true).first)
        XCTAssertEqual(request.content.title, NotificationScheduler.discreetTitle)
        XCTAssertEqual(request.content.body, NotificationScheduler.discreetReminderBody)
        XCTAssertTrue(request.content.userInfo.isEmpty)
        XCTAssertEqual(request.content.subtitle, "")
    }

    func testOnlyTheTwentySoonestAreScheduled() {
        let ahead = (1...25).map { note("\($0)", on: date(2, $0)) }
        let past = note("past", on: date(1, 5))
        let texts = requests([past] + ahead.reversed(), now: date(1, 10)).map(\.content.body)
        XCTAssertEqual(texts, (1...20).map(String.init))
    }

    func testCanRemindUntilEightTheDayBefore() {
        func can(_ now: Date) -> Bool { NotificationScheduler.canRemind(day: date(1, 23), now: now, calendar: calendar) }
        XCTAssertTrue(can(date(1, 22, 7, 59)))
        XCTAssertFalse(can(date(1, 22, 8)))
        XCTAssertFalse(can(date(1, 23, 7)))
    }
}
