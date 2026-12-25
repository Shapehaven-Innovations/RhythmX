//
//  TrackingMode.swift
//  RhythmX
//

import Foundation

/// Which kind of tracking an event or archived block belongs to.
/// Stored as an optional field so data written by 1.9.x (which has no mode) decodes unchanged.
enum TrackingMode: String, Codable, CaseIterable, Identifiable {
    case cycle
    case planning
    case menopause

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cycle:     return "Cycle"
        case .planning:  return "Planning"
        case .menopause: return "Menopause"
        }
    }

    /// What the mode is for, under its title in onboarding and Settings.
    var subtitle: String {
        switch self {
        case .cycle:     return "Periods, phases and how you feel"
        case .planning:  return "Fertile window, tests and temperature"
        case .menopause: return "Hot flashes, sleep and symptoms"
        }
    }
}
