//  PeriodSign.swift
//  "What is your period telling you?": six changes with their common reasons, and how many of her finished cycles
//  had the ones her logs can show. The reasons come from docs/research/menstrual-cycle-research.md, sections 3.1
//  to 3.6 and 3.8; that the womb tightens is from NHS: Period pain (checked 2026-12-25). Fixed text, never a
//  diagnosis. Pure.

import Foundation

enum PeriodSign: String, CaseIterable, Identifiable {
    case early, late, painful, heavy, spotting, light

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var reasons: String {
        switch self {
        case .early:    return "Age, smoking, or a shorter second half of the cycle"
        case .late:     return "Pregnancy, stress, illness, weight change or heavy exercise"
        case .painful:  return "The womb tightening, endometriosis or fibroids"
        case .heavy:    return "A cycle without ovulation, fibroids, polyps or a copper IUD"
        case .spotting: return "Birth control, an infection, polyps or pregnancy"
        case .light:    return "Birth control, stress, weight loss or heavy exercise"
        }
    }

    /// "You: 1 of your last 4". Pain and spotting have no count: the flow facts do not hold them.
    func yourLine(_ insights: FlowInsights) -> String? {
        guard insights.cycles.count >= CycleHistory.minimumCycles else { return nil }
        let matches: (FlowInsights.Cycle) -> Bool
        switch self {
        case .early: matches = { $0.length < FlowInsights.shortestUsual }
        case .late:  matches = { $0.length > FlowInsights.longestUsual && $0.length <= FlowInsights.longGap }
        case .heavy: matches = { $0.heavyDays > 0 }
        case .light: matches = \.isLightOnly
        case .painful, .spotting: return nil
        }
        // The usual ranges do not fit hormonal methods; heavy is judged by the person.
        if insights.rangesDoNotApply && self != .heavy { return nil }
        let count = insights.cycles.filter(matches).count
        return count == 0 ? nil : "You: \(count) of your last \(insights.cycles.count)"
    }
}
