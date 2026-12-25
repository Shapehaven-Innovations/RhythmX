//  EnergySummary.swift
//  The answers at the top of Your energy. Each topic is a few plain sentences worked out from `EnergyStory`; where
//  Apple Intelligence is available the on-device model rewords them, and every sentence it writes must be backed
//  by one of those facts or the plain sentences stay. No dates, notes or typed tags reach the model.

import Foundation

struct EnergySummary: Equatable {
    enum Topic: String, CaseIterable, Identifiable {
        case overview, phase, week, low, high

        var id: String { rawValue }

        var title: String {
            switch self {
            case .overview: return "Overview"
            case .phase:    return "This phase"
            case .week:     return "This week"
            case .low:      return "Low days"
            case .high:     return "High days"
            }
        }
    }

    struct Answer: Hashable, Identifiable {
        let topic: Topic
        /// One statement each, about low or about high energy but never both, so a check can tell them apart.
        let facts: [String]

        var id: Topic { topic }
        var plainText: String { facts.joined(separator: " ") }
    }

    /// Only topics with something to say.
    let answers: [Answer]
    /// The tags the facts name.
    let labels: Set<String>

    func answer(_ topic: Topic) -> Answer? { answers.first { $0.topic == topic } }

    static func make(story: EnergyStory, phase: Event.EventType) -> EnergySummary {
        guard story.hasEnough else { return EnergySummary(answers: [], labels: []) }
        let low = Side(name: "low", days: \.low, story: story), high = Side(name: "high", days: \.high, story: story)
        let over = CycleHistory.lastCyclesText(story.cycleCount)

        let here = story.phases.first { $0.phase == phase }
        let phaseFacts = [("low", here?.low ?? 0), ("high", here?.high ?? 0)].filter { $0.1 > 0 }.map {
            "You logged \($0.0) energy on \(days($0.1)) \(place(phase)) over \(over)."
        }
        let week = [story.weekLine].filter { !$0.isEmpty }
        var overview = [low.topPhase, high.topPhase].compactMap { $0 }
        if story.weekStandsOut { overview.append(story.weekLine) }
        if overview.count < 3, let together = low.companions.first ?? high.companions.first { overview.append(together) }

        let answers = [Answer(topic: .overview, facts: overview), Answer(topic: .phase, facts: phaseFacts), Answer(topic: .week, facts: week),
                       Answer(topic: .low, facts: low.companions + low.sleep), Answer(topic: .high, facts: high.companions + high.sleep)]
        return EnergySummary(answers: answers.filter { !$0.facts.isEmpty }, labels: Set(story.companions.map(\.label)))
    }

    private static func days(_ count: Int) -> String { count == 1 ? "1 day" : "\(count) days" }

    private static func place(_ phase: Event.EventType) -> String {
        phase == .menstrual ? "during your period" : "in your \(phase.rawValue) phase"
    }

    /// The facts about low, or about high, energy days.
    private struct Side {
        /// The phase with the most of them, when one leads.
        let topPhase: String?
        /// The two tags logged on most of them.
        let companions: [String]
        let sleep: [String]

        init(name: String, days: KeyPath<EnergyStory.PhaseDays, Int>, story: EnergyStory) {
            let total = story.phases.reduce(0) { $0 + $1[keyPath: days] }
            let ranked = story.phases.sorted { $0[keyPath: days] > $1[keyPath: days] }
            if total >= 2, let top = ranked.first, ranked.count < 2 || top[keyPath: days] > ranked[1][keyPath: days] {
                topPhase = "\(top[keyPath: days]) of your \(total) \(name) energy days were \(EnergySummary.place(top.phase))."
            } else {
                topPhase = nil
            }
            let count: KeyPath<EnergyStory.Companion, Int> = name == "low" ? \.low : \.high
            companions = story.companions.filter { $0[keyPath: count] >= 2 }
                .sorted { ($1[keyPath: count], $0.label) < ($0[keyPath: count], $1.label) }.prefix(2)
                .map { "You logged \($0.label) on \($0[keyPath: count]) \(name) energy days." }
            let hours = name == "low" ? story.sleep?.low : story.sleep?.high
            sleep = hours.map { ["You slept \(EnergyStory.hoursText($0)) on average before \(name) energy days."] } ?? []
        }
    }
}

// MARK: - On-device wording

struct EnergySummaryWriter {
    static let limit = 420

    static let instructions = """
    You reword facts from the person's own energy log so they read as one short, calm, friendly note. \
    Address the person as you. Write one sentence for each fact, in the same order, and do not join facts. \
    Keep every number, tag, phase and weekday exactly as given. \
    Do not add causes, reasons, comparisons, predictions, advice, or anything the facts do not say. \
    No greeting, dashes, lists, or emoji.
    """

    /// Tests pass a fixed answer and a fake.
    var availability: () -> Bool = { OnDeviceModel.isAvailable }
    var generate: (_ instructions: String, _ prompt: String) async throws -> String = OnDeviceModel.respond

    static func prompt(for answer: EnergySummary.Answer) -> String {
        (["Facts:"] + answer.facts.map { "- \($0)" }).joined(separator: "\n")
    }

    /// The model's wording, or nil when it is unavailable, fails or says something the facts do not.
    func text(for answer: EnergySummary.Answer, labels: Set<String>) async -> String? {
        guard availability(), let raw = try? await generate(Self.instructions, Self.prompt(for: answer)) else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return Self.isBacked(text, by: answer, labels: labels) ? text : nil
    }

    // MARK: Checks

    /// The shared text rules, then each sentence against the facts: everything it names must stand together in one fact.
    static func isBacked(_ text: String, by answer: EnergySummary.Answer, labels: Set<String>) -> Bool {
        let source = answer.plainText
        // "Low energy" and "Heavy flow" read as library tags too: what the facts say themselves is allowed.
        let named = labels.filter { source.contains($0) }.union(InsightTextValidator.mentionedTagLabels(in: source))
        guard InsightTextValidator.isAcceptable(text, limit: limit, allowedTagLabels: named,
                                                allowedNumbers: InsightTextValidator.numbers(in: source), sourceText: source) else { return false }
        let facts = answer.facts.map { claims(in: $0, labels: labels) }
        let sentences = text.components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        // No fact is dropped and none is said twice.
        guard sentences.count == facts.count else { return false }
        return zip(sentences, facts).allSatisfy { claims(in: $0, labels: labels) == $1 }
    }

    /// The only words the model may add or leave out. Any other word must be in the fact, so a cause ("gave"), a
    /// negation ("didn't") or another unit ("months") never passes.
    private static let neutral: Set<String> = [
        "you", "your", "logged", "noted", "recorded", "tagged", "had", "have", "was", "were", "been", "came", "come", "up", "showed", "appeared",
        "the", "a", "an", "on", "of", "in", "over", "across", "during", "for", "and", "with", "this", "these", "those", "that", "there",
        "about", "also", "energy", "day", "days",
    ]

    /// What a sentence claims: its numbers, tags and every word that is not `neutral`, in order. "3 of your 5 low energy
    /// days were in your luteal phase" is not "3 of your 5 luteal phase days had low energy".
    private static func claims(in sentence: String, labels: Set<String>) -> [String] {
        var rest = sentence
        // Longest first, each as one word, so "Low Mood" says nothing about low energy.
        for (index, label) in labels.sorted(by: { ($1.count, $0) < ($0.count, $1) }).enumerated() {
            rest = rest.replacingOccurrences(of: label, with: " tag\(index)tag ", options: .caseInsensitive)
        }
        return rest.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty && !neutral.contains($0) }
    }
}
