//  TagLibrary.swift

import Foundation

enum TagLibrary {
    static let tags: [TagCategory: [String]] = [
        .symptom: [
            "Cramps", "Bloating", "Headache", "Fatigue", "Back Pain",
            "Nausea", "Breast Tenderness", "Pelvic Pain", "Spotting",
            "Poor Sleep", "Hot Flashes", "Night Sweats", "Flow"
        ],
        .mood: [
            "Irritable", "Anxious", "Happy", "Low Energy", "Focused",
            "Mood Swings", "Calm", "Emotional", "Motivated",
            "Energetic", "Confident", "Angry", "Stressed", "Tired", "Sad"
        ],
        .dietary: [
            "Chocolate Craving", "Salty Craving", "Increased Appetite",
            "Decreased Appetite", "Sweet Craving", "Carbohydrate Craving",
            "Increased Thirst"
        ],
        .exercise: [
            "Light Walk", "Yoga", "High Intensity", "Rest Day",
            "Stretching", "Swimming", "Cycling", "Jog", "Run", "Strength Training",
            "Pilates", "Hiking", "Dance", "Weightlifting", "Rowing", "Elliptical", "Boxing"
        ],
        .medication: [
            "Ibuprofen", "Naproxen", "Birth Control", "Iron Supplement",
            "Magnesium", "Vitamin D", "Acetaminophen"
        ],
        .cervicalMucus: [
            "Dry", "Sticky", "Creamy", "Egg White"
        ],
        .basalTemp: [
            "Low BBT", "Medium BBT", "High BBT", "Elevated BBT"
        ],
        // Custom tags only; its former library tags are under Symptom.
        .other: [],
        .planning: [
            "Ovulation Test Negative", "Ovulation Test Faint", "Ovulation Test Positive",
            "Ovulation Test Peak", "Intercourse", "Fertility Supplement"
        ],
        .menopause: [
            "Hot Flashes", "Night Sweats", "Poor Sleep", "Brain Fog", "Joint Pain",
            "Vaginal Dryness", "Low Libido", "Heart Palpitations"
        ],
        .skin: [],
        .intimacy: [
            "Sex", "Protected", "Unprotected", "Oral", "Solo", "Orgasm",
            "High Libido", "Low Libido", "Painful Sex", "Spotting After Sex", "Affection"
        ]
    ]

    /// Categories in the order the tag form shows them for a mode. The mode's own category comes first;
    /// the rest of `TagCategory.allCases` stays reachable under "More".
    static func categories(for mode: TrackingMode) -> [TagCategory] {
        let base: [TagCategory]
        switch mode {
        case .cycle:     base = [.symptom, .mood, .dietary, .exercise, .medication, .cervicalMucus, .basalTemp, .other]
        case .planning:  base = [.planning, .cervicalMucus, .basalTemp, .mood, .symptom, .medication, .other]
        case .menopause: base = [.menopause, .mood, .symptom, .medication, .other]
        }
        return base + [.skin, .intimacy]
    }

    /// The categories shown in the Add Tags strip: the mode's, without Other (it is in "All categories").
    static func stripCategories(for mode: TrackingMode) -> [TagCategory] {
        categories(for: mode).filter { $0 != .other }
    }

    /// Tags that were listed under Other before they moved to Symptom. Stored `Other:` strings are kept.
    static let movedFromOther = ["Poor Sleep", "Water Retention", "Hot Flashes", "Night Sweats", "Mild Cramping"]

    /// Symptom tags no longer offered: Water Retention repeated Bloating, Mild Cramping repeated Cramps (which has a
    /// level). Days logged with them keep them, and counts still read them.
    static let retiredSymptoms = ["Water Retention", "Mild Cramping"]

    /// True for a stored retired tag, under Symptom or its older Other name. It is shown where it was logged, never offered.
    static func isRetired(raw: String) -> Bool {
        retiredSymptoms.contains { equivalent("Symptom:\($0)").contains(raw.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    /// Raw tags that mean the same event. Intimacy:Sex and Planning:Intercourse are one sex day.
    static func equivalent(_ raw: String) -> Set<String> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let pairs: [Set<String>] = [["Intimacy:Sex", "Planning:Intercourse"],
                                    ["Basal Temp:High BBT", "Basal Temp:Elevated BBT"]]
            + movedFromOther.map { ["Other:\($0)", "Symptom:\($0)"] }
        return pairs.first { $0.contains(trimmed) } ?? [trimmed]
    }

    /// Tags that may be logged more than once on the same day. Every other tag is one per day.
    private static let repeatable: Set<String> = ["Menopause:Hot Flashes", "Menopause:Night Sweats"]

    static func isRepeatable(_ category: TagCategory, _ value: String) -> Bool {
        repeatable.contains("\(category.rawValue):\(value.trimmingCharacters(in: .whitespacesAndNewlines))")
    }

    /// Same check for a stored "Category:Value" string.
    static func isRepeatable(raw: String) -> Bool {
        let parts = raw.split(separator: ":", maxSplits: 1)
        guard parts.count == 2,
              let category = TagCategory(rawValue: parts[0].trimmingCharacters(in: .whitespacesAndNewlines))
        else { return false }
        return isRepeatable(category, String(parts[1]))
    }
}
