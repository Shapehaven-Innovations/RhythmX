//  CalendarTravelTests.swift
//  Hosts the real month calendar and changes the time zone under it.

import SwiftUI
import XCTest
@testable import RhythmX

@MainActor
final class CalendarTravelTests: XCTestCase {
    private var window: UIWindow!
    private var savedRoot: UIViewController?
    private var savedZone: TimeZone!

    @MainActor
    private final class Selection: ObservableObject { @Published var date: Date? }

    private struct Host: View {
        @ObservedObject var selection: Selection
        let month: Date
        var body: some View { PhaseCalendarView(selectedDate: $selection.date, forecast: nil, month: month) }
    }

    override func setUp() async throws {
        savedZone = NSTimeZone.default
        window = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first }.first)
        savedRoot = window.rootViewController
    }

    override func tearDown() async throws {
        NSTimeZone.default = savedZone
        window.rootViewController = savedRoot
    }

    private func settle(_ t: Double = 0.8) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }

    private func picture() -> Data? {
        UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }.pngData()
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try XCTUnwrap(Calendar.current.date(from: DateComponents(year: year, month: month, day: day)))
    }

    /// The month on screen stays when the time zone changes, though the picked day is in another month. A day
    /// picked elsewhere afterwards still brings its month up.
    func testTravelKeepsTheMonthOnScreen() throws {
        NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let selection = Selection()
        selection.date = try date(2024, 12, 10)
        let root = Host(selection: selection, month: try date(2025, 3, 1))
            .environmentObject(EventStore(preview: true)).environmentObject(ArchivedDataStore())
            .environmentObject(AppSettings()).environmentObject(FertileStore()).environmentObject(NoteStore())
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        settle(1.5)
        let march = picture()

        NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        NotificationCenter.default.post(name: .NSSystemTimeZoneDidChange, object: nil)
        settle()
        XCTAssertEqual(selection.date, try date(2024, 12, 10), "the picked day keeps its date")
        XCTAssertEqual(picture(), march, "still on March")

        selection.date = try date(2024, 12, 12)
        settle()
        XCTAssertNotEqual(picture(), march, "a day picked elsewhere brings its month up")
    }
}
