//  DayNote.swift
//  A note she puts on a calendar day, with an optional sticker and reminder. Never part of a cycle.

import Foundation

/// The app's own shapes, always drawn in the theme accent (`NoteStickerView`).
enum NoteSticker: String, Codable, CaseIterable {
    case full, crescent, ring, waning, wave, glint
}

struct DayNote: Codable, Identifiable, Equatable {
    static let maxLength = 200

    let id: UUID
    /// "2027-01-23" (`FertileWindow.dayKey`): the day itself, so travel never moves a note.
    var day: String
    var text: String
    var sticker: NoteSticker?
    var remindsDayBefore: Bool
    var showsInAppleCalendar: Bool
    let createdAt: Date

    init(id: UUID = UUID(), on date: Date, text: String, sticker: NoteSticker? = nil, remindsDayBefore: Bool = false,
         showsInAppleCalendar: Bool = true, createdAt: Date = Date(), calendar: Calendar = .current) {
        self.id = id
        self.day = FertileWindow.dayKey(date, calendar: calendar)
        self.text = text
        self.sticker = sticker
        self.remindsDayBefore = remindsDayBefore
        self.showsInAppleCalendar = showsInAppleCalendar
        self.createdAt = createdAt
    }

    /// A sticker this version does not know reads as none, so a newer backup still opens.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        day = try c.decode(String.self, forKey: .day)
        text = try c.decode(String.self, forKey: .text)
        sticker = (try? c.decodeIfPresent(NoteSticker.self, forKey: .sticker)) ?? nil
        remindsDayBefore = try c.decode(Bool.self, forKey: .remindsDayBefore)
        showsInAppleCalendar = try c.decode(Bool.self, forKey: .showsInAppleCalendar)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
    }

    /// The start of the note's day in `calendar`.
    func date(calendar: Calendar = .current) -> Date? {
        PlanningInsights.date(fromDayKey: day, calendar: calendar)
    }

    static func cleaned(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
    }

    /// Any past day, and up to one year ahead.
    static func canAdd(on date: Date, today: Date, calendar: Calendar = .current) -> Bool {
        guard let last = calendar.date(byAdding: .year, value: 1, to: calendar.startOfDay(for: today)) else { return false }
        return calendar.startOfDay(for: date) <= last
    }
}
