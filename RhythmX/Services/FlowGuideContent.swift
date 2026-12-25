//  FlowGuideContent.swift
//  The five "What your flow says" topics, the emergency list, and what the ranges cover. Every statement comes
//  from docs/research/menstrual-cycle-research.md, sections 3.0 to 3.5, and each topic carries its sources.
//  Fixed text: no writer, on-device or otherwise, may rewrite it. Never a diagnosis or a personal risk, nothing
//  about colour, moon phases or personality. "Get urgent care" for hourly soaking and for heavy bleeding with
//  dizziness is deliberately more cautious than the pages cited.

import Foundation

struct FlowGuideSource: Equatable, Identifiable {
    let title: String
    let url: URL
    var id: String { title }

    private init(_ title: String, _ url: String) {
        self.title = title
        self.url = URL(string: url)!
    }

    static let figo = FlowGuideSource("FIGO systems for normal and abnormal bleeding (2023 review)",
                                      "https://pmc.ncbi.nlm.nih.gov/articles/PMC10952771/")
    static let cdcHeavy = FlowGuideSource("CDC: Heavy menstrual bleeding",
                                          "https://www.cdc.gov/female-blood-disorders/about/heavy-menstrual-bleeding.html")
    static let owhProblems = FlowGuideSource("Office on Women's Health: Period problems",
                                             "https://womenshealth.gov/menstrual-cycle/period-problems")
    static let owhCycle = FlowGuideSource("Office on Women's Health: Your menstrual cycle",
                                          "https://womenshealth.gov/menstrual-cycle/your-menstrual-cycle")
    static let nhsHeavy = FlowGuideSource("NHS: Heavy periods", "https://www.nhs.uk/conditions/heavy-periods/")
    static let nhsMissed = FlowGuideSource("NHS: Stopped or missed periods",
                                           "https://www.nhs.uk/conditions/stopped-or-missed-periods/")
    static let nhsIrregular = FlowGuideSource("NHS: Irregular periods", "https://www.nhs.uk/conditions/irregular-periods/")
    static let nhsBetween = FlowGuideSource(
        "NHS: Bleeding between periods",
        "https://www.nhs.uk/common-health-questions/womens-health/what-causes-bleeding-between-periods/")
    static let lightReview = FlowGuideSource("Light periods in teens and young adults (2022 review)",
                                             "https://pmc.ncbi.nlm.nih.gov/articles/PMC8972894/")
    static let ageStudy = FlowGuideSource("Study of 600,000 menstrual cycles (2019)",
                                          "https://pmc.ncbi.nlm.nih.gov/articles/PMC6710244/")
    static let ovarianInsufficiency = FlowGuideSource("Guideline: premature ovarian insufficiency (2024)",
                                                      "https://pmc.ncbi.nlm.nih.gov/articles/PMC11631070/")
    static let pcosGuideline = FlowGuideSource("International PCOS guideline (2023)",
                                               "https://pmc.ncbi.nlm.nih.gov/articles/PMC10505534/")
    static let smokingStudy = FlowGuideSource("Study of lifestyle and the menstrual cycle (2002)",
                                              "https://pubmed.ncbi.nlm.nih.gov/12410008/")
    static let nhsEctopic = FlowGuideSource("NHS: Ectopic pregnancy", "https://www.nhs.uk/conditions/ectopic-pregnancy/")
    static let nhsPelvic = FlowGuideSource("NHS: Pelvic inflammatory disease",
                                           "https://www.nhs.uk/conditions/pelvic-inflammatory-disease-pid/")
    static let nhsToxicShock = FlowGuideSource("NHS: Toxic shock syndrome", "https://www.nhs.uk/conditions/toxic-shock-syndrome/")
    static let nhsPain = FlowGuideSource("NHS: Period pain", "https://www.nhs.uk/conditions/period-pain/")
    static let cdcPregnancy = FlowGuideSource("CDC: Urgent maternal warning signs",
                                              "https://www.cdc.gov/hearher/maternal-warning-signs/index.html")
    static let owhPMDD = FlowGuideSource(
        "Office on Women's Health: PMDD",
        "https://womenshealth.gov/menstrual-cycle/premenstrual-syndrome/premenstrual-dysphoric-disorder-pmdd")
}

struct FlowGuideEntry: Equatable, Identifiable {
    let topic: FlowInsights.Topic
    let title: String
    let usual: String
    let reasons: String
    let clinician: [String]
    let urgent: [String]
    /// Shown in place of `urgent` when the topic alone is never urgent.
    var urgentNote: String?
    let sources: [FlowGuideSource]

    var id: String { topic.id }
}

struct FlowHelpGroup: Equatable, Identifiable {
    let title: String
    let signs: [String]
    var id: String { title }
}

enum FlowGuideContent {
    static let title = "What your flow says"
    static let helpTitle = "When to get care"
    static let helpIntro = "Most changes are not urgent. Get care the same day for:"
    static let helpAll = "See all signs, including emergencies"
    /// The signs closest to flow, always on screen; the rest of `help` opens under them.
    static var helpMain: [String] { [soaking, heavyWithSymptoms, missedPeriod] }

    static let help: [FlowHelpGroup] = [
        FlowHelpGroup(title: "Call emergency services or go to an emergency department", signs: [
            "Sudden, intense belly pain with feeling very dizzy, fainting, feeling sick or looking very pale",
            "Pelvic pain that is severe or getting worse, or comes with heavy bleeding, dizziness, faintness, a very high temperature or being sick",
            "Sudden high fever, rash, vomiting, diarrhea or muscle aches while using a tampon or cup. Remove it and get emergency care",
            "Thoughts of hurting yourself or others",
        ]),
        FlowHelpGroup(title: "Get care immediately", signs: [
            "Pregnant and bleeding more than spotting",
            "After a pregnancy, soaking one or more pads in an hour, or clots bigger than an egg",
        ]),
        FlowHelpGroup(title: "Get urgent care the same day", signs: [
            soaking,
            heavyWithSymptoms,
            missedPeriod,
            "Pain that is severe or worse than usual, and painkillers have not helped",
        ]),
    ]

    static let helpSources: [FlowGuideSource] = [
        .nhsEctopic, .nhsBetween, .nhsPelvic, .nhsToxicShock, .nhsPain, .cdcPregnancy, .cdcHeavy, .owhProblems, .owhPMDD,
    ]

    private static let missedPeriod = "A missed period with unusual bleeding and belly pain, or pain low on one side or at the tip of "
        + "the shoulder"
    private static let soaking = "Soaking a pad or tampon every hour for several hours"
    private static let heavyWithSymptoms = "Heavy bleeding with dizziness, fainting, chest pain or trouble breathing"

    static let entries: [FlowGuideEntry] = [
        FlowGuideEntry(
            topic: .heavy, title: "Heavy",
            usual: "Heavy is judged by how bleeding affects your life, not by an amount. Signs that often go with it are "
                + "changing protection every 1 to 2 hours, clots larger than a US quarter (about 2.5 cm), bleeding through "
                + "clothes, bleeding for more than 7 to 8 days, and feeling tired.",
            reasons: "The first years of having periods, the time after a pregnancy, the years before menopause, a copper "
                + "IUD, blood thinners, fibroids, polyps and adenomyosis. It can also be associated with an inherited bleeding "
                + "disorder, especially if periods were heavy from the first one. Rarely, heavy periods can be a sign of womb cancer.",
            clinician: [
                "Bleeding gets in the way of your life, or you notice any sign above",
                "Heavy since your first period, or bleeding problems in your family",
                "Heavy bleeding along with bleeding between periods or after sex",
            ],
            urgent: [soaking, heavyWithSymptoms, "Heavy bleeding when you could be pregnant"],
            sources: [.cdcHeavy, .owhProblems, .nhsHeavy, .figo]),
        FlowGuideEntry(
            topic: .light, title: "Light",
            usual: "Periods of about two days or less, or much lighter than your usual, are often normal variation or an "
                + "effect of hormonal birth control. Bleeding also gets slightly shorter with age.",
            reasons: "Hormonal birth control, normal variation, age, weight loss and heavy exercise. A new change that "
                + "continues can be associated with eating too little for how active you are, stress, thyroid or prolactin "
                + "changes, PMOS (formerly PCOS) or early ovarian insufficiency.",
            clinician: [
                "Light periods along with missed periods, hot flashes before age 40, nipple discharge or weight loss",
                "You are trying to conceive without success",
                "Light bleeding after a missed period: take a pregnancy test first",
            ],
            urgent: ["Light bleeding after a missed period, with belly pain"],
            sources: [.lightReview, .ageStudy, .figo, .ovarianInsufficiency, .nhsBetween]),
        FlowGuideEntry(
            topic: .long, title: "Late or long",
            usual: "For adults, one period start to the next is usually 24 to 38 days. Some guidance uses 35 days as the "
                + "upper end. In the first years of having periods, up to 45 days is common.",
            reasons: "Pregnancy, breastfeeding, hormonal birth control, the first years of having periods, the years before "
                + "menopause, stress, weight change and heavy exercise. When none of these apply, a pattern that continues can "
                + "be associated with PMOS (formerly PCOS), thyroid or prolactin changes, or early ovarian insufficiency.",
            clinician: [
                "Three missed periods in a row, or 90 days without a period, and you are not pregnant",
                "Cycles regularly longer than the usual range",
                "Under 40, with absent or irregular periods for four months or more",
                "Missed periods with hair growth, acne, weight change or tiredness",
            ],
            urgent: ["A missed period with unusual bleeding and belly pain"],
            sources: [.owhProblems, .nhsMissed, .figo, .pcosGuideline, .ovarianInsufficiency, .nhsBetween]),
        FlowGuideEntry(
            topic: .short, title: "Early or short",
            usual: "Cycles get a few days shorter through the 30s and 40s, and an occasional short cycle is common. For "
                + "adults, under 24 days is shorter than usual. For teens it is under 21 days.",
            reasons: "Age, a shorter second half of the cycle, smoking, and spotting that was counted as a period. A pattern "
                + "that continues can be associated with cycles without ovulation, thyroid changes, or bleeding between periods "
                + "that looks like a period.",
            clinician: [
                "Cycles that keep coming under 24 days, or under 21 days for teens",
                "Short cycles with heavy bleeding or tiredness",
                "A new pattern of bleeding between periods",
            ],
            urgent: [heavyWithSymptoms],
            sources: [.owhProblems, .nhsIrregular, .figo, .ageStudy, .smokingStudy]),
        FlowGuideEntry(
            topic: .irregular, title: "Irregular",
            usual: "Some variation is normal. Current guidance treats cycles as regular when the shortest and longest over "
                + "six months are within about 7 to 9 days of each other. The limit is 7 days for ages 26 to 41, and 9 days "
                + "for ages 18 to 25 and 42 to 45.",
            reasons: "Age, stress, weight change, heavy exercise, illness and natural variation. A wider pattern that "
                + "continues can be associated with PMOS (formerly PCOS), thyroid or prolactin changes, early ovarian "
                + "insufficiency, or eating too little for how active you are.",
            clinician: [
                "Your periods are irregular or your usual pattern changes",
                "Fewer than 8 cycles in a year, or any cycle over 90 days",
                "Bleeding that lasts longer than 7 days",
                "Irregular cycles with hair growth, acne or weight change",
                "Still irregular three years after your first period",
                "Under 40, with gaps of four months or more",
                "You are trying to conceive",
            ],
            urgent: [],
            urgentNote: "Irregular timing alone is not urgent. The signs under \(helpTitle) always apply.",
            sources: [.figo, .owhCycle, .nhsIrregular, .pcosGuideline, .ovarianInsufficiency]),
    ]

    static func entry(for topic: FlowInsights.Topic) -> FlowGuideEntry {
        entries.first { $0.topic == topic }!
    }

    static let cannotTellTitle = "What flow cannot tell you"
    static let cannotTell = "Flow and cycle length cannot show the cause of a change, and they cannot diagnose a condition. "
        + "Only a clinician can check that."

    static let appliesTitle = "Who these ranges apply to"
    static let applies = "Adults who are not using hormonal birth control. They do not fit pregnancy, the months after a birth, "
        + "breastfeeding or the time after menopause. Teens have wider ranges. After 45, more variation is expected. Heavy "
        + "bleeding is worth checking whatever birth control you use. The signs under \(helpTitle) apply to everyone."

    static let rangesHeldBack = "You logged birth control. The usual ranges do not fit hormonal methods, so cycle length and light "
        + "flow are not marked here."
    static let howCounted = "Only Light and Heavy count. Flow logged as Medium, or without a level, is left out."
    static let footer = InsightDetailContent.footer
}
