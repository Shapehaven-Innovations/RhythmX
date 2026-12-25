//  PhaseNow.swift
//  The "Your phase now" cards on Today (Cycle and Planning): what hormones usually do on this day, what she
//  logged in this phase, and the next thing coming up. Pure.

import Foundation

enum PhaseNow {
    enum Destination: Equatable {
        /// Possible today, with this hormone's line highlighted.
        case hormone(HormoneCurve.Hormone)
        case cycle
    }

    struct Card: Equatable, Identifiable {
        let eyebrow: String
        let text: String
        let link: String
        /// The phase whose moon stands in front.
        let phase: Event.EventType
        let destination: Destination

        var id: String { eyebrow }
    }

    /// Empty without a running cycle.
    static func cards(history: CycleHistory, overview: CycleOverview?) -> [Card] {
        guard let overview else { return [] }
        let body = body(day: overview.day, length: overview.length)
        var cards = [
            Card(eyebrow: "In your body", text: body.text, link: "What is \(body.hormone.inSentence)?", phase: overview.phase,
                 destination: .hormone(body.hormone)),
            Card(eyebrow: "In your logs", text: logs(history: history, phase: overview.phase), link: "See your cycles",
                 phase: .menstrual, destination: .cycle),
        ]
        if let next = overview.upcoming.first {
            cards.append(Card(eyebrow: "Coming up", text: text(for: next), link: "See what is next", phase: next.phase, destination: .cycle))
        }
        return cards
    }

    /// The typical pattern on this day. Checked 2026-12-25 against Cleveland Clinic (10132-menstrual-cycle).
    static func body(day: Int, length: Int) -> (text: String, hormone: HormoneCurve.Hormone) {
        let length = HormoneCurve.clampedLength(length)
        switch HormoneCurve.templateDay(Double(min(day, length)), length: length) {
        case ..<6:  return ("Estrogen and progesterone are usually low now.", .estrogen)
        case ..<13: return ("Estrogen is usually rising now. It builds the lining of the uterus.", .estrogen)
        case ..<17: return ("LH usually surges around now. It tells the ovary to release an egg.", .lh)
        case ..<21: return ("Progesterone is usually rising now. It gets the lining of the uterus ready for a pregnancy.", .progesterone)
        case ..<24: return ("Progesterone is usually high now. It gets the lining of the uterus ready for a pregnancy.", .progesterone)
        default:    return ("Progesterone is usually falling now. When it is low, a period starts.", .progesterone)
        }
    }

    private static func logs(history: CycleHistory, phase: Event.EventType) -> String {
        guard history.hasEnough else {
            return CycleHistory.neededLine(finished: history.cycles.count, then: "Then your own pattern shows here.")
        }
        // Not on Home, where others may see it.
        let picks = TagFormLogic.headlineSymptoms(for: phase).filter { $0.raw != "Symptom:Higher Libido" }
        return history.possibleLine(picks, in: phase) ?? "No common symptom of this phase in \(history.lastCyclesText)."
    }

    private static func text(for next: CycleOverview.Upcoming) -> String {
        guard let date = next.date?.formatted(.dateTime.month(.abbreviated).day()) else { return "\(next.title)." }
        switch next.kind {
        case .symptom: return "\(next.title) may start around \(date)."
        case .ovulation: return "Ovulation may be near on \(date). Estimate only."
        case .fertile: return "\(next.title) around \(date). Estimate only."
        case .period:  return "\(next.title) around \(date)."
        }
    }
}

private extension HormoneCurve.Hormone {
    /// "progesterone", but "LH" stays as it is.
    var inSentence: String { self == .lh || self == .fsh ? name : name.lowercased() }
}
