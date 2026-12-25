//
//  PhaseGuideContent.swift
//

import Foundation

struct PhaseGuideSection: Identifiable, Equatable {
    let id: Int
    let title: String
    let lines: [String]
}

struct PhaseGuideEntry: Equatable {
    let heading: String
    let timing: [String]
    let sections: [PhaseGuideSection]
}

enum PhaseGuideParser {
    /// Splits one raw phase block on blank lines: heading, timing, then titled sections.
    /// Does not alter any wording.
    static func parse(_ raw: String) -> PhaseGuideEntry {
        let paragraphs = raw
            .components(separatedBy: "\n\n")
            .map { $0.split(separator: "\n", omittingEmptySubsequences: true).map(String.init) }
            .filter { !$0.isEmpty }
        let heading = paragraphs.first?.first ?? ""
        let timing = paragraphs.count > 1 ? paragraphs[1] : []
        let sections = paragraphs.dropFirst(2).enumerated().map { index, lines in
            PhaseGuideSection(id: index, title: lines[0], lines: Array(lines.dropFirst()))
        }
        return PhaseGuideEntry(heading: heading, timing: timing, sections: sections)
    }
}

enum PhaseGuideContent {
    /// Order matches Event.EventType.allCases: menstrual, follicular, ovulation, luteal.
    static let raw: [String] = [
"""
1. Menstrual Phase

Approximate Timing: Day 1 to Day 5
(Overlaps with the early part of the follicular phase)

What’s Happening Biologically
Hormones: Levels of estrogen and progesterone are relatively low at the start of menstruation because the corpus luteum (leftover from the previous cycle) is no longer producing high levels of progesterone.
Uterine Lining: The endometrium (uterine lining) sheds, leading to menstrual bleeding.

Pregnancy Probability
Very Low: Since menstruation generally marks the beginning of a new cycle and ovulation is still roughly 10–14 days away, the probability of becoming pregnant is minimal during this time. However, it is not absolutely zero-especially if someone has a shorter cycle or if sperm remains viable in the reproductive tract for several days.

Common Mood & Symptoms
Mood: Some individuals may experience relief from premenstrual syndrome (PMS) symptoms once bleeding begins, while others might still feel mood fluctuations (cramps, fatigue, irritability).
Physical Symptoms: Cramping (dysmenorrhea), bloating, backaches, breast tenderness, and headaches. Energy levels may be lower.

Tips/Benefits:
Warm compresses or gentle heat can help relieve cramps.
People who exercise regularly tend to have less period pain.
Iron-rich foods or supplements may help if you’re prone to low iron due to menstrual blood loss (consult with a healthcare provider for personalized advice).

Sources
Office on Women’s Health (womenshealth.gov): Your menstrual cycle; Your menstrual cycle and your health; Premenstrual syndrome.
Cleveland Clinic (my.clevelandclinic.org): Dysmenorrhea; Ovulation pain; Basal body temperature.
""",
"""
2. Follicular Phase

Approximate Timing: Day 1 until ovulation
(Begins on Day 1, overlaps with menstruation until bleeding stops; continues up to ovulation)

What’s Happening Biologically
Hormones: Follicle-stimulating hormone (FSH) from the pituitary gland stimulates ovarian follicles to develop. Estrogen levels begin to rise.
Ovarian Follicles: Several follicles start to mature, but usually only one becomes dominant and is prepared for ovulation.
Uterine Lining: The endometrium starts to thicken again under rising estrogen levels.

Pregnancy Probability
Increasing but Still Moderate: The closer you get to ovulation (toward the end of the follicular phase), the higher the chance of pregnancy if unprotected intercourse occurs. Sperm can survive up to about five days in fertile cervical mucus.

Common Mood & Symptoms
Mood: Energy may be higher and memory may be better in the first half of the cycle. Some people notice no change.
Physical Symptoms: A possible gradual boost in libido, more cervical fluid that is thinner and more elastic (“fertile mucus”), and potentially fewer PMS-like symptoms compared to the luteal phase.

Tips/Benefits:
Regular exercise is good through the whole cycle. Go by how you feel.
If trying to conceive, tracking cervical mucus changes or using ovulation predictor kits can be helpful toward the end of the follicular phase.

Sources
Office on Women’s Health (womenshealth.gov): Your menstrual cycle; Your menstrual cycle and your health; Premenstrual syndrome.
Cleveland Clinic (my.clevelandclinic.org): Dysmenorrhea; Ovulation pain; Basal body temperature.
""",
"""
3. Ovulatory Phase

Approximate Timing: Usually 12 to 14 days before your next period
(Around the middle of a 28-day cycle, later in a longer one)

What’s Happening Biologically
Hormones: A surge in luteinizing hormone (LH) triggers the dominant follicle in the ovary to release the mature egg (ovum).
Ovulation: The egg is released into the fallopian tube, where it remains viable for about 12–24 hours.

Pregnancy Probability
Peak Fertility Window: This is the highest probability time for conception. Sperm present in the reproductive tract around ovulation (up to five days prior, day of, or shortly after) can fertilize the egg.

Common Mood & Symptoms
Mood: This varies a lot. Some people notice no change.
Physical Symptoms: Some individuals experience mild pelvic twinges (Mittelschmerz), increased cervical mucus (clear, stretchy, “egg white” consistency), possibly a slight increase in basal body temperature after ovulation.

Tracking Your Fertile Window
Fertile Window: In RhythmX, the fertile window runs from five days before the Ovulatory phase through its last day. Egg White cervical mucus and a High basal temperature can help you confirm it.
Adjusting It: Tap a day on the Calendar and use “Fertile window” to add or remove that day if your own signs say otherwise.
Not Contraception: The window shown is an estimate and not a reliable method of birth control.

Basal Body Temperature (BBT)
What It Is: Your resting temperature, taken first thing in the morning before getting out of bed. It rises slightly after ovulation, typically by less than half a degree Fahrenheit (about 0.3 °C).
Confirms, Doesn’t Predict: A rise that stays up for three or more days suggests ovulation has already happened. Under Basal Temp, pick High on those days.
Reading It Well: Measure at the same time each day after a full night’s sleep. Illness, alcohol, travel, and poor sleep can shift readings.

Tips/Benefits:
If trying to conceive, having intercourse in the days leading up to and including ovulation is key.
Some people feel an ache on one side around ovulation, usually for a few hours and up to 48. Heat can help. See a clinician if it is strong or lasts longer.

Sources
Office on Women’s Health (womenshealth.gov): Your menstrual cycle; Your menstrual cycle and your health; Premenstrual syndrome.
Cleveland Clinic (my.clevelandclinic.org): Dysmenorrhea; Ovulation pain; Basal body temperature.
""",
"""
4. Luteal Phase

Approximate Timing: After ovulation until your next period

What’s Happening Biologically
Hormones: After the egg is released, the follicle transforms into the corpus luteum, which secretes progesterone (and some estrogen). Progesterone prepares the uterus for a possible pregnancy.
Uterine Lining: The endometrium becomes more glandular and thicker to potentially support an embryo.

Pregnancy Probability
Higher Early in the Luteal Phase, Then Decreases:
If fertilization and implantation occur, progesterone remains high (supported by human chorionic gonadotropin, or hCG) to sustain pregnancy.
If no implantation occurs, progesterone production drops, leading to the shedding of the uterine lining (menstruation).

Common Mood & Symptoms
Mood: PMS or PMDD symptoms can come in the days before a period. Changing hormone levels may play a role. Symptoms may include irritability, low mood, anxiety, mood swings.
Physical Symptoms: Bloating, breast tenderness, fatigue, food cravings, changes in bowel habits, possible fluid retention.

Basal Body Temperature (BBT)
Higher Temperature: Temperature typically stays higher through the luteal phase while progesterone is elevated, then drops shortly before or as your period starts.
Staying Elevated: If it stays up and your period is late, it may be worth taking a pregnancy test and talking with a clinician.

Tips/Benefits:
Regular exercise through the whole month, enough sleep and healthy meals help some people with PMS symptoms.
Tracking symptoms can help identify patterns and better manage the physical and emotional fluctuations.

Sources
Office on Women’s Health (womenshealth.gov): Your menstrual cycle; Your menstrual cycle and your health; Premenstrual syndrome.
Cleveland Clinic (my.clevelandclinic.org): Dysmenorrhea; Ovulation pain; Basal body temperature.
"""
]
}
