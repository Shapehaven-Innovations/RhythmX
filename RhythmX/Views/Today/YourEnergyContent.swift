//  YourEnergyContent.swift
//  The Your energy sheet: the glowing disc that asks and logs, then her own energy by phase, the week ahead, what
//  goes with low and high days and the sleep before them. All from `EnergyStory`; below three finished cycles one
//  card says how many more are needed.

import SwiftUI

struct YourEnergyContent: View {
    let story: EnergyStory
    let phase: Event.EventType
    let palette: AuraPalette
    let isLogged: (TagPick) -> Bool
    let onLog: (TagPick) -> Void
    /// Screenshots pass a writer that never runs the model.
    var writer = EnergySummaryWriter()

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var headline: CGFloat = 42

    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        ask
        if story.hasEnough {
            EnergySummaryCard(summary: EnergySummary.make(story: story, phase: phase), writer: writer)
            phasesCard
            weekCard
            companionsCard
            if let sleep = story.sleep { sleepCard(sleep) }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                AuraCardTitle(title: "Your energy pattern")
                CyclesNeeded(count: story.cycleCount,
                             then: "Then this shows your low and high energy days by phase, the week ahead and what goes with them.")
                Text(EnergyHistory.hormoneLine(for: phase))
                    .font(.footnote)
                    .foregroundColor(DS.Color.auraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .auraCard()
        }
    }

    // MARK: - Disc

    private var ask: some View {
        Group {
            if isLarge {
                VStack(spacing: DS.Spacing.md) {
                    ZStack {
                        MoonDisc(diameter: 150, palette: palette)
                        MoonPhaseView(phase: phase.moonPhase, color: phase.defaultPhaseColor, size: 56)
                    }
                    question
                    VStack(spacing: 10) { buttons }
                }
            } else {
                ZStack {
                    MoonDisc(diameter: 264, palette: palette)
                    VStack(spacing: 0) {
                        MoonPhaseView(phase: phase.moonPhase, color: phase.defaultPhaseColor, size: 34)
                            .padding(.bottom, 10)
                        question
                        HStack(spacing: 10) { buttons }.padding(.top, 14)
                    }
                    .frame(width: 216)
                }
                .frame(height: 296)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var question: some View {
        VStack(spacing: 0) {
            Text("How is your").font(.body).foregroundColor(DS.Color.auraSecondaryText)
            Text("Energy")
                .font(.system(size: min(headline, isLarge ? 76 : 52), weight: .bold))
                .foregroundColor(DS.Color.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("today?").font(.footnote).foregroundColor(DS.Color.auraSecondaryText)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("How is your energy today?")
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var buttons: some View {
        logButton("Low", pick: EnergyHistory.fatigue, moon: .crescent)
        logButton("High", pick: EnergyHistory.increased, moon: .full)
    }

    private func logButton(_ title: String, pick: TagPick, moon: MoonPhase) -> some View {
        let done = isLogged(pick)
        let ink = done ? DS.Color.accent : DS.Color.onAccent
        return Button { if !done { onLog(pick) } } label: {
            HStack(spacing: 6) {
                if done {
                    Image(systemName: "checkmark").font(.footnote.weight(.bold)).frame(width: 20, height: 20)
                } else {
                    MoonPhaseView(phase: moon, color: ink, size: 20)
                }
                Text(title).font(.callout.weight(.semibold)).lineLimit(1)
            }
            .foregroundColor(ink)
            .padding(.horizontal, 15)
            .frame(minHeight: 44)
            .frame(maxWidth: isLarge ? .infinity : nil)
            .background(Capsule().fill(done ? DS.Color.accent.opacity(0.14) : DS.Color.accent))
            .overlay(Capsule().strokeBorder(DS.Color.accent, lineWidth: done ? 1.5 : 0))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // Not `disabled`: that fades the words.
        .allowsHitTesting(!done)
        .accessibilityRemoveTraits(done ? .isButton : [])
        .accessibilityLabel(done ? "\(title) energy, logged" : "Log \(title.lowercased()) energy")
    }

    // MARK: - By phase

    private var phasesCard: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 6))
        return VStack(alignment: .leading, spacing: 10) {
            AuraCardTitle(title: "Your energy by phase",
                          caption: "A fuller ring means more high energy days, last \(story.cycleCount) cycles")
            layout { ForEach(story.phases) { days in ring(days) } }
        }
        .auraCard()
    }

    private func ring(_ days: EnergyStory.PhaseDays) -> some View {
        let color = days.phase.defaultPhaseColor
        let name = days.phase == .menstrual ? "Period" : days.phase.rawValue.capitalized
        let layout = isLarge ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(spacing: 4))
        return layout {
            ZStack {
                Circle().stroke(color.opacity(0.22), lineWidth: 7)
                if let share = days.share, share > 0 {
                    Circle().trim(from: 0, to: share)
                        .stroke(color, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                MoonPhaseView(phase: days.phase.moonPhase, color: color, size: 34)
            }
            .padding(5)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 80)
            VStack(alignment: isLarge ? .leading : .center, spacing: 1) {
                Text(name).font(.footnote.weight(.semibold)).foregroundColor(DS.Color.primaryText)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text("\(days.high) high").font(.footnote).foregroundColor(DS.Color.auraSecondaryText)
                Text("\(days.low) low").font(.footnote).foregroundColor(DS.Color.auraSecondaryText)
                if days.phase == phase { Text("Now").font(.footnote.weight(.bold)).foregroundColor(DS.Color.accent) }
            }
        }
        .frame(maxWidth: .infinity, alignment: isLarge ? .leading : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)\(days.phase == phase ? ", now" : ""): \(days.high) high and \(days.low) low energy days")
    }

    // MARK: - Week ahead

    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            AuraCardTitle(title: "The week ahead",
                          caption: story.week.isEmpty ? nil : "A higher wave means more energy on these days before")
            if !story.week.isEmpty {
                if isLarge {
                    ForEach(story.week) { day in
                        Text("**\(Self.name(of: day, in: story.week)):** \(day.summary)")
                            .font(.subheadline)
                            .foregroundColor(DS.Color.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    WeekWave(week: story.week, phase: phase)
                }
            }
            Text(story.weekLine)
                .font(.footnote)
                .foregroundColor(DS.Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .auraCard()
    }

    static func name(of day: EnergyStory.WeekDay, in week: [EnergyStory.WeekDay]) -> String {
        day.id == week.first?.id ? "Today" : day.date.formatted(.dateTime.weekday(.abbreviated))
    }

    // MARK: - Together

    private var companionsCard: some View {
        let peak = max(story.companions.map { max($0.low, $0.high) }.max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 10) {
            AuraCardTitle(title: "What goes with it", caption: story.companions.isEmpty ? nil : "Days logged together")
            if story.companions.isEmpty {
                Text("No other tag came up with your low or high days more than once in \(CycleHistory.lastCyclesText(story.cycleCount)).")
                    .font(.footnote)
                    .foregroundColor(DS.Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else if isLarge {
                ForEach(story.companions) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.label).font(.subheadline.weight(.semibold))
                        Text("\(row.low) low, \(row.high) high").font(.subheadline)
                    }
                    .foregroundColor(DS.Color.primaryText)
                    .accessibilityElement(children: .combine)
                }
            } else {
                HStack {
                    Text("Low energy")
                    Spacer()
                    Text("High energy")
                }
                .font(.footnote.weight(.semibold))
                .foregroundColor(DS.Color.primaryText)
                .accessibilityHidden(true)
                VStack(spacing: 14) {
                    ForEach(story.companions) { row in companion(row, peak: peak) }
                }
            }
        }
        .auraCard()
    }

    private func companion(_ row: EnergyStory.Companion, peak: Int) -> some View {
        HStack(spacing: 8) {
            CountBar(days: row.low, peak: peak, color: DS.Color.accent, isLeading: false)
            Text(row.label)
                .font(.footnote.weight(.semibold))
                .foregroundColor(DS.Color.primaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 100)
            CountBar(days: row.high, peak: peak, color: DS.Color.phase2, isLeading: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.label): \(row.low) low energy days, \(row.high) high energy days")
    }

    // MARK: - Sleep

    private func sleepCard(_ sleep: EnergyStory.Sleep) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            AuraCardTitle(title: "Sleep the night before", caption: "Average, from Apple Health")
            if let low = sleep.low { sleepRow("Before a low day", hours: low, color: DS.Color.accent) }
            if let high = sleep.high { sleepRow("Before a high day", hours: high, color: DS.Color.phase2) }
        }
        .auraCard()
    }

    private func sleepRow(_ title: String, hours: Double, color: Color) -> some View {
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())
        return VStack(alignment: .leading, spacing: 4) {
            layout {
                Text(title).font(.subheadline)
                if !isLarge { Spacer(minLength: 8) }
                Text(EnergyStory.hoursText(hours)).font(.subheadline.weight(.bold)).monospacedDigit()
            }
            .foregroundColor(DS.Color.primaryText)
            GeometryReader { geo in
                Capsule().fill(DS.Color.accent.opacity(0.12))
                    .overlay(alignment: .leading) { Capsule().fill(color).frame(width: geo.size.width * min(hours / 9, 1)) }
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Her energy in a few sentences, with topics to pick from. The plain sentences show at once; where Apple Intelligence
/// is available its wording takes their place when it is ready and has passed the checks.
struct EnergySummaryCard: View {
    let summary: EnergySummary
    let writer: EnergySummaryWriter

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: EnergySummary.Topic?
    @State private var written: [EnergySummary.Answer: String] = [:]
    @State private var writing = false

    private var answer: EnergySummary.Answer? { picked.flatMap(summary.answer) ?? summary.answers.first }

    var body: some View {
        if let answer {
            VStack(alignment: .leading, spacing: 12) {
                AuraCardTitle(title: "What your logs show")
                Text(written[answer] ?? answer.plainText)
                    .font(.body)
                    .foregroundColor(DS.Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                if writing || written[answer] != nil {
                    Label(writing ? "Writing on this device" : "Written on this device with Apple Intelligence", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(DS.Color.accent)
                        .rhythmBreatheSymbol(isActive: writing && !reduceMotion)
                }
                if summary.answers.count > 1 {
                    FlowLayout(spacing: 8) { ForEach(summary.answers) { chip($0.topic, isPicked: $0 == answer) } }
                }
            }
            .auraCard()
            .task(id: answer) { await write(answer) }
        }
    }

    private func chip(_ topic: EnergySummary.Topic, isPicked: Bool) -> some View {
        Button { picked = topic } label: {
            Text(topic.title)
                .font(.subheadline.weight(isPicked ? .semibold : .regular))
                .foregroundColor(isPicked ? DS.Color.onAccent : DS.Color.primaryText)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(isPicked ? DS.Color.accent : DS.Color.accent.opacity(0.12)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    /// Once per answer. Picking another topic cancels this one.
    private func write(_ answer: EnergySummary.Answer) async {
        writing = false
        guard written[answer] == nil, writer.availability() else { return }
        writing = true
        let text = await writer.text(for: answer, labels: summary.labels)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
            written[answer] = text
            writing = false
        }
    }
}

/// A count and its bar, growing away from the label in the middle.
private struct CountBar: View {
    let days: Int
    let peak: Int
    let color: Color
    let isLeading: Bool

    var body: some View {
        GeometryReader { geo in
            // Ten points a day, as drawn, until the longest bar would not fit.
            let unit = min(10, max(geo.size.width - 26, 0) / CGFloat(peak))
            HStack(spacing: 6) {
                if !isLeading { number }
                if days > 0 { Capsule().fill(color).frame(width: max(unit * CGFloat(days), 8), height: 14) }
                if isLeading { number }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: isLeading ? .leading : .trailing)
        }
        .frame(height: 18)
    }

    private var number: some View {
        Text("\(days)").font(.footnote).foregroundColor(DS.Color.auraSecondaryText).monospacedDigit().fixedSize()
    }
}

/// The coming seven days as the app's waves: higher where her cycles had more high energy days.
struct WeekWave: View {
    let week: [EnergyStory.WeekDay]
    let phase: Event.EventType

    private static let size = CGSize(width: 352, height: 150)

    var body: some View {
        ZStack {
            ScenePane(tint: phase)
            GeometryReader { geo in
                let points = week.indices.map { point($0, in: geo.size) }
                let wave = Self.wave(points, in: geo.size)
                wave.offsetBy(dx: 0, dy: -8).fill(DS.Color.waveBack.opacity(0.35))
                wave.fill(DS.Color.waveMid.opacity(0.5))
                wave.offsetBy(dx: 0, dy: 12).fill(DS.Color.sceneFront.opacity(0.6))
                ForEach(Array(week.enumerated()), id: \.element.id) { index, day in
                    let isToday = index == 0
                    Circle()
                        .fill(isToday ? phase.defaultPhaseColor : .white)
                        .overlay(Circle().strokeBorder(.white, lineWidth: isToday ? 2.5 : 0))
                        .frame(width: isToday ? 18 : 9, height: isToday ? 18 : 9)
                        .position(points[index])
                    Text(YourEnergyContent.name(of: day, in: week))
                        .font(.caption.weight(isToday ? .bold : .medium))
                        .foregroundColor(.white)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .fixedSize()
                        .position(x: points[index].x, y: geo.size.height - 14)
                }
            }
        }
        .aspectRatio(Self.size, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(week.map { "\(YourEnergyContent.name(of: $0, in: week)): \($0.summary)" }.joined(separator: ". "))
    }

    private func point(_ index: Int, in size: CGSize) -> CGPoint {
        let scale = size.width / Self.size.width
        return CGPoint(x: (28 + CGFloat(index) * 49.3) * scale, y: (104 - week[index].level * 78) * scale)
    }

    private static func wave(_ points: [CGPoint], in size: CGSize) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last else { return }
            path.move(to: CGPoint(x: -20, y: size.height + 20))
            path.addLine(to: CGPoint(x: -20, y: first.y))
            path.addLine(to: first)
            for (from, to) in zip(points, points.dropFirst()) {
                let reach = (to.x - from.x) / 2
                path.addCurve(to: to, control1: CGPoint(x: from.x + reach, y: from.y), control2: CGPoint(x: to.x - reach, y: to.y))
            }
            path.addLine(to: CGPoint(x: size.width + 20, y: last.y))
            path.addLine(to: CGPoint(x: size.width + 20, y: size.height + 20))
            path.closeSubpath()
        }
    }
}
