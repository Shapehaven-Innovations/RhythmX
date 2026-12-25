//  YourCycleContent.swift
//  The Your cycle sheet, opened by the Cycle day tile: the moon wheel around the glowing disc, the mood line,
//  what is coming up, this cycle beside her finished ones (with their light and heavy days) and this cycle so far.

import SwiftUI

struct YourCycleContent: View {
    let overview: CycleOverview
    let flow: FlowInsights?
    let palette: AuraPalette

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        MoonWheel(overview: overview, palette: palette)
        moodLine
        upcomingCard
        barsCard
        soFarCard
    }

    private var moodLine: some View {
        let line = CycleOverview.moodLine(for: overview.phase)
        return (Text(line.lead).fontWeight(.semibold).foregroundColor(DS.Color.primaryText)
            + Text(" \(line.rest)").foregroundColor(DS.Color.auraSecondaryText))
            .font(.body)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }

    // MARK: - Coming up

    private var upcomingCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            AuraCardTitle(title: "Coming up")
            ForEach(overview.upcoming) { item in
                if item.id != overview.upcoming.first?.id { Divider() }
                row(item)
            }
        }
        .auraCard()
    }

    private func row(_ item: CycleOverview.Upcoming) -> some View {
        let date = item.date.map { $0.formatted(.dateTime.month(.abbreviated).day()) }
        return HStack(spacing: 10) {
            MoonPhaseView(phase: item.phase.moonPhase, color: item.phase.defaultPhaseColor, size: 32)
                .frame(width: 34, height: 34)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.subheadline.weight(.semibold)).foregroundColor(DS.Color.primaryText)
                    Text(item.detail).font(.footnote).foregroundColor(DS.Color.auraSecondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                if let date {
                    Text(date).font(.footnote.weight(.bold)).foregroundColor(DS.Color.primaryText).fixedSize()
                }
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Finished cycles

    private var barsCard: some View {
        // A little room past the longest bar.
        let widest = Double(max(overview.bars.map(\.length).max() ?? 0, overview.length, overview.day)) * 1.07
        return VStack(alignment: .leading, spacing: 8) {
            AuraCardTitle(title: "This cycle and your last ones", caption: "Days from one period to the next")
            ForEach(overview.bars) { bar in
                barRow(name: bar.start.formatted(.dateTime.month(.abbreviated).day()), value: "\(bar.length) days", isNow: false) { width in
                    Capsule().fill(DS.Color.phase4.opacity(0.32)).frame(width: width * Double(bar.length) / widest)
                }
                if let text = flow?.cycles.first(where: { $0.start == bar.start }).flatMap(FlowInsights.flowText) {
                    Text(text)
                        .font(.caption)
                        .foregroundColor(DS.Color.auraSecondaryText)
                        .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : 58)
                        .padding(.top, -4)
                }
            }
            barRow(name: "Now", value: "day \(overview.day)", isNow: true) { width in
                ZStack(alignment: .leading) {
                    Capsule().strokeBorder(DS.Color.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: width * Double(max(overview.length, overview.day)) / widest)
                    Capsule().fill(DS.Color.accent).frame(width: max(width * Double(overview.day) / widest, 22))
                }
            }
            if overview.bars.count < CycleHistory.minimumCycles {
                CyclesNeeded(count: overview.bars.count, then: "Then your usual days show under Coming up.").padding(.top, 6)
            }
        }
        .auraCard()
    }

    private func barRow<Bar: View>(name: String, value: String, isNow: Bool, @ViewBuilder bar: @escaping (CGFloat) -> Bar) -> some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Text(name)
                .font(.footnote.weight(isNow ? .bold : .regular))
                .foregroundColor(isNow ? DS.Color.primaryText : DS.Color.auraSecondaryText)
                .frame(minWidth: isLarge ? nil : 48, alignment: .leading)
            GeometryReader { geo in bar(geo.size.width) }.frame(height: 22)
            Text(value)
                .font(.footnote.weight(.bold))
                .foregroundColor(DS.Color.primaryText)
                .monospacedDigit()
                .frame(minWidth: isLarge ? nil : 52, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isNow ? "Now, day \(overview.day) of about \(overview.length)" : "\(name), \(value)")
    }

    // MARK: - This cycle so far

    private var soFarCard: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: dynamicTypeSize.isAccessibilitySize ? 5 : 11)
        return VStack(alignment: .leading, spacing: 10) {
            AuraCardTitle(title: "This cycle so far", caption: "Stronger color means more tags that day")
            LazyVGrid(columns: columns, spacing: 7) {
                ForEach(overview.soFar) { day in dayDot(day) }
            }
            .accessibilityHidden(true)
            Text(overview.soFarLine)
                .font(.footnote)
                .foregroundColor(DS.Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .auraCard()
    }

    private func dayDot(_ day: CycleOverview.LoggedDay) -> some View {
        let level = min(day.count, 3)
        return ZStack {
            if level == 0 {
                Circle().strokeBorder(DS.Color.separator, lineWidth: 1.5)
            } else {
                Circle().fill(DS.Color.accent.opacity(0.12 + 0.24 * Double(level)))
            }
            Text("\(day.day)")
                .font(.caption.weight(.semibold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .foregroundColor(level == 0 ? DS.Color.auraSecondaryText : level == 1 ? DS.Color.primaryText : DS.Color.onAccent)
                .padding(2)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

// MARK: - Wheel

/// A dot for each day of her cycle around the disc, a moon in the middle of each phase, and today's moon lit.
struct MoonWheel: View {
    let overview: CycleOverview
    let palette: AuraPalette

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var headline: CGFloat = 54

    /// The drawing's size; everything scales with the width there is.
    private static let size = CGSize(width: 378, height: 360)
    private static let ring: CGFloat = 154
    private static let disc: CGFloat = 236

    var body: some View {
        VStack(spacing: DS.Spacing.md) {
            GeometryReader { geo in
                let scale = geo.size.width / Self.size.width
                ZStack {
                    MoonDisc(diameter: Self.disc * scale, palette: palette)
                    ForEach(overview.wheel) { day in
                        mark(day, scale: scale).offset(offset(day.day, scale: scale))
                    }
                    if dynamicTypeSize.isAccessibilitySize {
                        MoonPhaseView(phase: overview.phase.moonPhase, color: overview.phase.defaultPhaseColor, size: 64 * scale)
                    } else {
                        words.frame(width: Self.disc * 0.82 * scale)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .aspectRatio(Self.size, contentMode: .fit)
            .frame(maxWidth: Self.size.width)
            if dynamicTypeSize.isAccessibilitySize { words }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["Day \(overview.day) of about \(overview.length)", overview.phaseLine, overview.periodLine]
            .filter { !$0.isEmpty }.joined(separator: ". "))
    }

    private var words: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        return VStack(spacing: 4) {
            Text(overview.phaseLine.uppercased())
                .font(.caption.weight(.bold))
                .tracking(isLarge ? 1 : 2)
                .foregroundColor(DS.Color.auraSecondaryText)
                .lineLimit(isLarge ? nil : 1)
                .minimumScaleFactor(0.6)
            Text("Day \(overview.day)")
                .font(.system(size: min(headline, 76), weight: .bold))
                .foregroundColor(DS.Color.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if !overview.periodLine.isEmpty {
                Text(overview.periodLine)
                    .font(.callout)
                    .foregroundColor(DS.Color.auraSecondaryText)
                    .lineLimit(isLarge ? nil : 2)
                    .minimumScaleFactor(0.8)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func offset(_ day: Int, scale: CGFloat) -> CGSize {
        let angle = (Double(day) - 0.5) / Double(max(overview.wheel.count, 1)) * 2 * .pi
        return CGSize(width: Self.ring * scale * sin(angle), height: -Self.ring * scale * cos(angle))
    }

    @ViewBuilder
    private func mark(_ day: CycleOverview.WheelDay, scale: CGFloat) -> some View {
        let color = day.phase.defaultPhaseColor
        switch day.mark {
        case .hidden:
            EmptyView()
        case .dot:
            // Long cycles sit closer together.
            let dot = min(9, 2 * .pi * Self.ring / CGFloat(max(overview.wheel.count, 1)) * 0.45) * scale
            Circle().fill(color.opacity(day.isAhead ? 0.4 : 1)).frame(width: dot, height: dot)
        case .moon:
            MoonPhaseView(phase: day.phase.moonPhase, color: color, size: 28 * scale)
        case .today:
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [color.opacity(0.7), color.opacity(0)], center: .center, startRadius: 0, endRadius: 40 * scale))
                    .frame(width: 80 * scale, height: 80 * scale)
                Circle().fill(DS.Color.cardBackground).frame(width: 42 * scale, height: 42 * scale)
                MoonPhaseView(phase: day.phase.moonPhase, color: color, size: 34 * scale)
            }
        }
    }
}
