//  InsightRevealViews.swift
//  The moving parts of the daily insight pull-up: the text that reveals line by line under a soft shimmer
//  (a TextRenderer over the real line layout), the "Where you are" chart whose curves draw themselves left to
//  right and whose marker glows, and the sheet's aura background. Every part
//  takes its moment from `InsightReveal`, so a screenshot can render any point of the animation.

import Charts
import SwiftUI

// MARK: - Text

/// Draws each laid-out line up to its reveal progress with a feathered edge, and a moonlit shimmer at the edge.
/// While text streams in, every line is shown and the shimmer sweeps the last line.
struct RevealTextRenderer: TextRenderer {
    var elapsed: Double
    var reveal: InsightReveal
    var streaming: Bool
    /// 0 to 1, the streaming shimmer's position on the last line.
    var sweep: Double
    var glint: Color

    var animatableData: Double {
        get { elapsed }
        set { elapsed = newValue }
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        let lines = Array(layout)
        for (index, line) in lines.enumerated() {
            let progress = streaming ? 1 : reveal.lineProgress(index, at: elapsed)
            guard progress > 0 else { continue }
            let rect = line.typographicBounds.rect
            let shimmer: Double? = streaming
                ? (index == lines.count - 1 ? sweep : nil)
                : InsightReveal.shimmerCenter(lineProgress: progress)
            if progress >= 1 && shimmer == nil {
                ctx.draw(line)
                continue
            }
            ctx.drawLayer { layer in
                layer.draw(line)
                let midY = rect.midY
                if progress < 1 {
                    let edge = rect.minX + rect.width * progress
                    layer.blendMode = .destinationIn
                    layer.fill(Path(rect.insetBy(dx: -6, dy: -6)),
                               with: .linearGradient(Gradient(colors: [.black, .clear]),
                                                     startPoint: CGPoint(x: edge - 30, y: midY),
                                                     endPoint: CGPoint(x: edge, y: midY)))
                }
                if let shimmer {
                    let x = rect.minX + rect.width * shimmer - 18
                    layer.blendMode = .sourceAtop
                    layer.fill(Path(rect.insetBy(dx: -6, dy: -6)),
                               with: .linearGradient(Gradient(colors: [.clear, glint, .clear]),
                                                     startPoint: CGPoint(x: x - 34, y: midY),
                                                     endPoint: CGPoint(x: x + 34, y: midY)))
                }
            }
        }
    }
}

struct InsightRevealText: View {
    let text: String
    let elapsed: Double
    let reveal: InsightReveal
    var streaming: Bool = false
    var sweep: Double = 0

    @Environment(\.colorScheme) private var colorScheme

    private var base: some View {
        Text(text)
            .font(.title3.weight(.semibold))
            .foregroundColor(DS.Color.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The word-by-word reveal uses a text renderer (iOS 18); before that the text simply shows.
    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                base.textRenderer(RevealTextRenderer(elapsed: elapsed, reveal: reveal, streaming: streaming, sweep: sweep,
                                                     glint: DS.Color.moon.opacity(colorScheme == .dark ? 0.95 : 0.85)))
            } else {
                base
            }
        }
        .accessibilityLabel(text)
    }
}

// MARK: - Chart

/// "Where you are": typical curves (Cycle, Planning) or the 8-week trend (Menopause).
struct InsightCurveChart: View {
    let chart: InsightDetailContent.Chart
    /// 0 to 1, how much of the curve is drawn.
    let progress: Double
    /// 0 to 1, the marker's glow.
    let glow: Double

    /// Quarter-day samples across the cycle, for the curves.
    static func sampleDays(_ length: Int) -> [Double] {
        Array(stride(from: 1.0, through: Double(max(length, 1)), by: 0.25))
    }

    var body: some View {
        switch chart {
        case let .hormones(day, length, band):
            hormones(day: day, length: length, band: band)
        case let .menopauseTrend(weeks):
            trend(weeks)
        case .none:
            EmptyView()
        }
    }

    private static let yDomain: ClosedRange<Double> = -16...106

    private func hormones(day: Int, length: Int, band: ClosedRange<Double>?) -> some View {
        let marker = HormoneCurve.marker(day: day, length: length)
        let xDomain = 0.5...(Double(length) + 0.5)
        let markerShown = InsightReveal.markerOpacity(curveProgress: progress, xFraction: marker.xFraction)
        return VStack(alignment: .leading, spacing: 6) {
            ZStack {
                // Band, grid and the phase bars, always there.
                Chart {
                    if let band {
                        RectangleMark(xStart: .value("Day", band.lowerBound - 0.5), xEnd: .value("Day", band.upperBound + 0.5),
                                      yStart: .value("Level", 0), yEnd: .value("Level", 102))
                            .foregroundStyle(DS.Color.phase3.opacity(0.18))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    ForEach([25.0, 50.0, 75.0], id: \.self) { y in
                        RuleMark(y: .value("Level", y))
                            .foregroundStyle(DS.Color.separator.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 0.5))
                    }
                    ForEach(HormoneCurve.phaseBands(length: length), id: \.phase) { item in
                        RectangleMark(xStart: .value("Day", Double(item.days.lowerBound) - 0.35),
                                      xEnd: .value("Day", Double(item.days.upperBound) + 0.35),
                                      yStart: .value("Level", -14), yEnd: .value("Level", -9))
                            .foregroundStyle(item.phase.defaultPhaseColor)
                            .clipShape(Capsule())
                    }
                }
                .chartScaled(x: xDomain, y: Self.yDomain)

                // The curves, drawn in from the left.
                Chart {
                    // Dense LineMark samples (LinePlot needs iOS 18).
                    ForEach(Self.sampleDays(length), id: \.self) { d in
                        LineMark(x: .value("Day", d), y: .value("Level", HormoneCurve.level(.fsh, day: d, length: length)),
                                 series: .value("Hormone", "FSH"))
                            .foregroundStyle(by: .value("Hormone", "FSH"))
                    }
                    .lineStyle(HormoneCurve.Hormone.fsh.stroke())
                    ForEach(Self.sampleDays(length), id: \.self) { d in
                        LineMark(x: .value("Day", d), y: .value("Level", HormoneCurve.level(.lh, day: d, length: length)),
                                 series: .value("Hormone", "LH"))
                            .foregroundStyle(by: .value("Hormone", "LH"))
                    }
                    .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [4, 4]))
                    ForEach(Self.sampleDays(length), id: \.self) { d in
                        LineMark(x: .value("Day", d), y: .value("Level", HormoneCurve.level(.estrogen, day: d, length: length)),
                                 series: .value("Hormone", "Estrogen"))
                            .foregroundStyle(by: .value("Hormone", "Estrogen"))
                    }
                    .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    ForEach(Self.sampleDays(length), id: \.self) { d in
                        LineMark(x: .value("Day", d), y: .value("Level", HormoneCurve.level(.progesterone, day: d, length: length)),
                                 series: .value("Hormone", "Progesterone"))
                            .foregroundStyle(by: .value("Hormone", "Progesterone"))
                    }
                    .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round))
                }
                .chartForegroundStyleScale(["LH": DS.Color.phase3, "Estrogen": DS.Color.phase2,
                                            "Progesterone": DS.Color.accent, "FSH": HormoneCurve.Hormone.fsh.color])
                .chartScaled(x: xDomain, y: Self.yDomain)
                .mask(alignment: .leading) {
                    GeometryReader { geo in
                        Rectangle().frame(width: geo.size.width * progress)
                    }
                }

                // Today: the dotted rule and the glowing marker.
                Chart {
                    RuleMark(x: .value("Day", Double(marker.day)), yStart: .value("Level", -6), yEnd: .value("Level", 104))
                        .foregroundStyle(DS.Color.primaryText.opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [2, 3]))
                    PointMark(x: .value("Day", Double(marker.day)), y: .value("Level", marker.level))
                        .symbol {
                            ZStack {
                                Circle().fill(DS.Color.accent.opacity(0.16 + 0.22 * glow))
                                    .frame(width: 14 + 18 * glow, height: 14 + 18 * glow)
                                Circle().fill(DS.Color.accent)
                                    .frame(width: 10, height: 10)
                                    .overlay(Circle().strokeBorder(DS.Color.cardBackground, lineWidth: 2))
                            }
                        }
                        .annotation(position: .top, spacing: 8) {
                            Text("You").font(.caption2.weight(.bold)).foregroundColor(DS.Color.primaryText)
                                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        }
                }
                .chartScaled(x: xDomain, y: Self.yDomain)
                .opacity(markerShown)
            }
            .frame(height: 128)

            HStack {
                Text("Day 1")
                Spacer()
                Text("\(length / 2)")
                Spacer()
                Text("\(length)")
            }
            .font(.caption2)
            .foregroundColor(DS.Color.auraSecondaryText)
            .accessibilityHidden(true)

            legend
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HormoneCurve.summary(day: day, length: length))
    }

    private var legend: some View {
        FlowLayout(spacing: 12) {
            ForEach(HormoneCurve.Hormone.allCases, id: \.self) { hormone in
                HStack(spacing: 5) {
                    HormoneKey(hormone: hormone)
                    Text(hormone.name)
                }
            }
        }
        .font(.caption)
        .foregroundColor(DS.Color.primaryText)
    }

    private func trend(_ weeks: [Int]) -> some View {
        let peak = Double(max(weeks.max() ?? 1, 1))
        return VStack(alignment: .leading, spacing: 6) {
            Chart {
                ForEach(Array(weeks.enumerated()), id: \.offset) { index, count in
                    BarMark(x: .value("Week", index), y: .value("Hot flashes", Double(count) * progress), width: .ratio(0.55))
                        .foregroundStyle(index == weeks.count - 1 ? DS.Color.accent : DS.Color.accent.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
            }
            .chartYScale(domain: 0...(peak * 1.15))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 110)
            HStack {
                Text("8 weeks ago")
                Spacer()
                Text("This week")
            }
            .font(.caption2)
            .foregroundColor(DS.Color.auraSecondaryText)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hot flashes in each of the last 8 weeks: \(weeks.map(String.init).joined(separator: ", ")). This week \(weeks.last ?? 0).")
    }
}

private extension View {
    /// The same plot area in every layer: fixed domains, no axes, no legend.
    func chartScaled(x: ClosedRange<Double>, y: ClosedRange<Double>) -> some View {
        self.chartXScale(domain: x)
            .chartYScale(domain: y)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .chartPlotStyle { $0.frame(maxWidth: .infinity, maxHeight: .infinity) }
    }
}

// MARK: - Background

/// The sheet's background: the page's Phase Aura, still, in the colours of the phase.
struct InsightSheetBackground: View {
    let phase: Event.EventType?

    var body: some View {
        PhaseAuraBackground()
            .environment(\.auraPhase, phase)
            .ignoresSafeArea()
    }
}

/// Behind the sheet's content and scrolling with it: a few glints around the disc, clear of the words, and on light
/// pages the app's waves at the very end (dark pages have theirs in the aura).
struct InsightSheetSky: View {
    /// Without a disc only the glint beside the title is clear of the words.
    let hasDisc: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            Canvas { ctx, size in
                let color = colorScheme == .dark ? DS.Color.moon : .white
                let glints = [(0.79, 58.0, 6.0), (0.072, 196, 7), (0.937, 214, 6), (0.063, 452, 6), (0.947, 440, 7)]
                for (x, y, s) in glints.prefix(hasDisc ? 5 : 1) {
                    ctx.fill(AuraStarCanvas.glint(x: x * size.width, y: y, size: s), with: .color(color.opacity(0.9)))
                }
            }
            .frame(height: 480)
            Spacer(minLength: 0)
            if colorScheme == .light {
                WaveBackground()
                    .frame(height: 190)
                    .overlay(alignment: .bottom) { sea.frame(height: 500).offset(y: 500) }
                    .opacity(0.4)
            }
        }
        .accessibilityHidden(true)
    }

    /// The waves' colour carried on under the home indicator and when the page is pulled past its end.
    private var sea: some View {
        ZStack {
            DS.Color.waveBack.opacity(WaveBackground.opacities[0])
            DS.Color.waveMid.opacity(WaveBackground.opacities[1])
            DS.Color.waveFront.opacity(WaveBackground.opacities[2])
        }
    }
}
