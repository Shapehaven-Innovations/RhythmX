//  HormoneLogsCards.swift
//  Possible today: the typical hormone curves with the days she logged each symptom lined up under them, and
//  what each hormone does. The curves are a typical pattern, never her levels; the dots are only her own logs
//  over finished cycles, placed by phase (`CycleHistory.days`). Tapping a hormone highlights its line.

import SwiftUI

struct HormoneLogsCards: View {
    let day: Int
    let length: Int
    let picks: [TagPick]
    let history: CycleHistory
    /// 0 to 1, how much of the curves is drawn.
    let progress: Double

    @State private var highlighted: HormoneCurve.Hormone?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `highlight` starts with that hormone's line on ("What is progesterone?" on Today).
    init(day: Int, length: Int, picks: [TagPick], history: CycleHistory, highlight: HormoneCurve.Hormone? = nil, progress: Double) {
        self.day = day
        self.length = length
        self.picks = picks
        self.history = history
        self.progress = progress
        _highlighted = State(initialValue: highlight)
    }

    static let emptyText = "After \(CycleHistory.minimumCycles) finished cycles, the days you log line up under the curves."

    var body: some View {
        logsCard
        meaningsCard.id(Self.meaningsID)
    }

    /// Where "What is progesterone?" scrolls to.
    static let meaningsID = "meanings"

    // MARK: - Curves and logs

    private var marker: HormoneCurve.Marker { HormoneCurve.marker(day: day, length: length) }

    private var logsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            cardTitle("Hormones and your logs", note: "Typical pattern")
            VStack(alignment: .leading, spacing: 4) {
                markerLabel
                HormoneLines(marker: marker, length: length, highlighted: highlighted, progress: progress)
                    .frame(height: 112)
                axis
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(HormoneCurve.summary(day: day, length: length))
            if history.hasEnough {
                ForEach(picks) { pick in
                    Divider()
                    row(pick)
                }
            }
            Text(caption)
                .font(.caption)
                .foregroundColor(DS.Color.auraSecondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .auraCard()
    }

    /// Centred over today's line, kept inside the card at both ends of the cycle.
    private var markerLabel: some View {
        Text("You, day \(marker.day)")
            .font(.caption.weight(.bold))
            .foregroundColor(DS.Color.primaryText)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .fixedSize()
            .hidden()
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geo in
                    let x = CycleScale(length: length, width: geo.size.width).x(Double(marker.day))
                    Text("You, day \(marker.day)")
                        .font(.caption.weight(.bold))
                        .foregroundColor(DS.Color.primaryText)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .fixedSize()
                        .alignmentGuide(.leading) { -min(max(x - $0.width / 2, 0), geo.size.width - $0.width) }
                        .frame(width: geo.size.width, alignment: .leading)
                }
            }
            .opacity(InsightReveal.markerOpacity(curveProgress: progress, xFraction: marker.xFraction))
    }

    private var axis: some View {
        HStack {
            Text("Day 1")
            Spacer()
            Text("\(length)")
        }
        .overlay {
            GeometryReader { geo in
                Text("\(length / 2)")
                    .position(x: CycleScale(length: length, width: geo.size.width).x(Double(length / 2)), y: geo.size.height / 2)
            }
        }
        .font(.caption2)
        .foregroundColor(DS.Color.auraSecondaryText)
    }

    private func row(_ pick: TagPick) -> some View {
        let days = history.days(for: pick, inCycleOf: length)
        return VStack(alignment: .leading, spacing: 6) {
            Text(pick.value)
                .font(.footnote.weight(.semibold))
                .foregroundColor(DS.Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            if days.isEmpty {
                Text("Not logged in \(history.lastCyclesText).")
                    .font(.caption)
                    .foregroundColor(DS.Color.auraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                LogDots(days: days, today: marker.day, length: length)
                    .frame(height: 14)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days.isEmpty ? "\(pick.value), not logged in \(history.lastCyclesText)"
            : "\(pick.value), logged around cycle \(days.count == 1 ? "day" : "days") "
                + "\(TemplateInsightWriter.listed(days.map(String.init))) over \(history.lastCyclesText)")
    }

    private var caption: String {
        guard history.hasEnough else { return Self.emptyText }
        return "Dots are days you logged it, over \(history.lastCyclesText), placed by phase."
            + (picks.contains { $0.value == "Food Cravings" } ? " Food Cravings counts every craving tag." : "")
    }

    // MARK: - What each one does

    private var meaningsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            cardTitle("What each one does", note: "Tap to highlight its line")
                .padding(.bottom, 8)
            ForEach(HormoneCurve.Hormone.allCases, id: \.self) { hormone in
                Divider()
                meaning(hormone)
            }
            Divider()
            Text("\(HormoneCurve.typicalNote) \(HormoneCurve.meaningSource).")
                .font(.caption)
                .foregroundColor(DS.Color.auraSecondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .auraCard()
        .sensoryFeedback(.selection, trigger: highlighted)
    }

    private func meaning(_ hormone: HormoneCurve.Hormone) -> some View {
        let isOn = highlighted == hormone
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { highlighted = isOn ? nil : hormone }
        } label: {
            HStack(spacing: 10) {
                HormoneKey(hormone: hormone)
                VStack(alignment: .leading, spacing: 1) {
                    Text(hormone.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(DS.Color.primaryText)
                    Text(hormone.meaning)
                        .font(.footnote)
                        .foregroundColor(DS.Color.auraSecondaryText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isOn ? DS.Color.accent : DS.Color.auraSecondaryText)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(hormone.name). \(hormone.meaning)")
        .accessibilityHint("Highlights its line in the graph")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func cardTitle(_ title: String, note: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                titleText(title)
                Spacer(minLength: 8)
                noteText(note)
            }
            VStack(alignment: .leading, spacing: 2) {
                titleText(title)
                noteText(note)
            }
        }
    }

    private func titleText(_ title: String) -> some View {
        Text(title)
            .font(.title3.weight(.semibold))
            .foregroundColor(DS.Color.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func noteText(_ note: String) -> some View {
        Text(note).font(.caption).foregroundColor(DS.Color.auraSecondaryText)
    }
}

// MARK: - Drawing

/// Where a cycle day sits across the card: the same for the curves, today's line and the dots.
struct CycleScale {
    static let inset: CGFloat = 10
    let length: Int
    let width: CGFloat

    func x(_ day: Double) -> CGFloat {
        Self.inset + (day - 1) / Double(max(length - 1, 1)) * (width - 2 * Self.inset)
    }
}

extension HormoneCurve.Hormone {
    var color: Color {
        switch self {
        case .progesterone: return DS.Color.accent
        case .estrogen:     return DS.Color.phase2
        case .lh:           return DS.Color.phase3
        // The phase 4 colour is too faint for a dotted line on a dark card.
        case .fsh:          return Color(UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: 205 / 255, green: 189 / 255, blue: 240 / 255, alpha: 1)
            : UIColor(red: 93 / 255, green: 75 / 255, blue: 124 / 255, alpha: 1) })
        }
    }

    /// Each line has its own dash as well as its colour.
    func stroke(width: CGFloat = 2.4) -> StrokeStyle {
        switch self {
        case .progesterone, .estrogen: return StrokeStyle(lineWidth: width, lineCap: .round)
        case .lh:                      return StrokeStyle(lineWidth: width, lineCap: .butt, dash: [5, 3])
        case .fsh:                     return StrokeStyle(lineWidth: width, lineCap: .round, dash: [0.1, 5])
        }
    }
}

/// The four curves over the phase bars, with today's dotted line.
private struct HormoneLines: View {
    let marker: HormoneCurve.Marker
    let length: Int
    let highlighted: HormoneCurve.Hormone?
    let progress: Double

    private static let top = 106.0
    private static let bottom = -16.0

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let scale = CycleScale(length: length, width: size.width)
                for level in [25.0, 50, 75] {
                    ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y(level, size))); $0.addLine(to: CGPoint(x: size.width, y: y(level, size))) },
                               with: .color(DS.Color.separator.opacity(0.6)), lineWidth: 0.5)
                }
                for band in HormoneCurve.phaseBands(length: length) {
                    let from = scale.x(Double(band.days.lowerBound) - 0.4), to = scale.x(Double(band.days.upperBound) + 0.4)
                    ctx.fill(Path(roundedRect: CGRect(x: from, y: y(-9, size), width: to - from, height: 5), cornerRadius: 2.5),
                             with: .color(band.phase.defaultPhaseColor))
                }
            }
            Canvas { ctx, size in
                let scale = CycleScale(length: length, width: size.width)
                let samples = HormoneCurve.samples(length: length)
                ctx.clip(to: Path(CGRect(x: 0, y: 0, width: size.width * progress, height: size.height)))
                // The highlighted line goes on top.
                for hormone in HormoneCurve.Hormone.allCases.reversed().filter({ $0 != highlighted }) + [highlighted].compactMap({ $0 }) {
                    let path = Path { $0.addLines(samples.map { CGPoint(x: scale.x($0.day), y: y($0.value(hormone), size)) }) }
                    let dimmed = highlighted != nil && hormone != highlighted
                    ctx.stroke(path, with: .color(hormone.color.opacity(dimmed ? 0.25 : 1)),
                               style: hormone.stroke(width: hormone == highlighted ? 3.6 : 2.4))
                }
            }
            TodayLine(day: marker.day, length: length)
                .opacity(InsightReveal.markerOpacity(curveProgress: progress, xFraction: marker.xFraction))
        }
    }

    private func y(_ level: Double, _ size: CGSize) -> CGFloat {
        (Self.top - level) / (Self.top - Self.bottom) * size.height
    }
}

private struct TodayLine: View {
    let day: Int
    let length: Int

    var body: some View {
        Canvas { ctx, size in
            let x = CycleScale(length: length, width: size.width).x(Double(day))
            ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) },
                       with: .color(DS.Color.primaryText.opacity(0.6)), style: StrokeStyle(lineWidth: 1.2, dash: [2, 3]))
        }
    }
}

/// One dot per logged day, with today's line behind them.
private struct LogDots: View {
    let days: [Int]
    let today: Int
    let length: Int

    var body: some View {
        ZStack {
            TodayLine(day: today, length: length)
            Canvas { ctx, size in
                let scale = CycleScale(length: length, width: size.width)
                for day in days {
                    let dot = Path(ellipseIn: CGRect(x: scale.x(Double(day)) - 4, y: size.height / 2 - 4, width: 8, height: 8))
                    ctx.stroke(dot, with: .color(DS.Color.cardBackground), lineWidth: 2)
                    ctx.fill(dot, with: .color(DS.Color.accent))
                }
            }
        }
    }
}

/// The line as it looks in the graph.
struct HormoneKey: View {
    let hormone: HormoneCurve.Hormone

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 2, y: 2))
            path.addLine(to: CGPoint(x: 18, y: 2))
        }
        .stroke(hormone.color, style: hormone.stroke(width: 3))
        .frame(width: 20, height: 4)
        .accessibilityHidden(true)
    }
}
