//  PeriodSignsCard.swift
//  "What is your period telling you?" in the Cycles tab: six drawn scenes with their common reasons and her own counts,
//  then the flow guide and "When to get care". The scenes use only the app's own shapes:
//  the phase moons, the waves and the four-point glint. Cycle and Planning only.

import SwiftUI

struct PeriodSignsCard: View {
    let insights: FlowInsights
    @State private var detail: Detail?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private enum Detail: String, Identifiable {
        case guide, care
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuraCardTitle(title: "What is your period telling you?", caption: "Common reasons for each change")
            scenes
            status
            VStack(spacing: 0) {
                Divider()
                link(insights.worthALook.isEmpty ? "Read the flow guide" : "See what this can mean", .guide)
                Divider()
                link(FlowGuideContent.helpTitle, .care)
            }
        }
        .auraCard()
        .sheet(item: $detail) { FlowDetailView(insights: insights, startsAtCare: $0 == .care) }
    }

    @ViewBuilder
    private var scenes: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 18) { ForEach(PeriodSign.allCases) { tile($0) } }
        } else {
            Grid(horizontalSpacing: 12, verticalSpacing: 18) {
                ForEach([[PeriodSign.early, .late], [.painful, .heavy], [.spotting, .light]], id: \.self) { pair in
                    GridRow(alignment: .top) { ForEach(pair) { tile($0) } }
                }
            }
        }
    }

    private func tile(_ sign: PeriodSign) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            PeriodScene(sign: sign).padding(.bottom, 6)
            Text(sign.title).font(.title3.weight(.semibold)).foregroundColor(DS.Color.primaryText)
            Text(sign.reasons).font(.subheadline).foregroundColor(DS.Color.primaryText)
            if let line = sign.yourLine(insights) {
                Text(line).font(.caption.weight(.semibold)).foregroundColor(DS.Color.accent).padding(.top, 2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var status: some View {
        let count = insights.cycles.count
        if count < CycleHistory.minimumCycles {
            CyclesNeeded(count: count, then: "Then your own counts show here. Mark Light or Heavy when you log Flow.")
        }
        if !insights.worthALook.isEmpty {
            Label {
                Text("**Worth a look:** \(insights.worthALook.map { FlowGuideContent.entry(for: $0).title }.joined(separator: ", "))")
            } icon: {
                Image(systemName: "eye").foregroundColor(DS.Color.accent)
            }
            .font(.footnote)
            .foregroundColor(DS.Color.primaryText)
        }
    }

    private func link(_ title: String, _ target: Detail) -> some View {
        Button { detail = target } label: {
            HStack {
                Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.footnote).accessibilityHidden(true)
            }
            .foregroundColor(DS.Color.accent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Scenes

extension DS.Color {
    /// The front wave of a drawn scene. In dark mode Blush's own is nearly the card colour, so it is lifted; the other
    /// themes' are bright, so they are deepened until white words read on them.
    static var sceneFront: Color {
        let theme = DS.Theme.current
        return adaptive(light: theme.light.waveFront, dark: theme == .blush ? RGB(r: 112, g: 62, b: 104)
            : RGB.mix(theme.dark.waveFront, theme.dark.page, 0.6))
    }
}

/// The soft sky behind a scene: the phase's light from the top left, the moon's from the right.
struct ScenePane: View {
    let tint: Event.EventType
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                DS.Color.pageBackground
                glow(tint.defaultPhaseColor.opacity(isDark ? 0.6 : 0.38), radius: w * 0.75).position(x: w * 0.15, y: h * 0.1)
                glow(isDark ? DS.Color.accent.opacity(0.16) : DS.Color.moon.opacity(0.45), radius: w * 0.6).position(x: w * 0.95, y: h * 0.5)
            }
        }
        .clipped()
    }

    private func glow(_ color: Color, radius: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color, color.opacity(0)], center: .center, startRadius: 0, endRadius: radius))
            .frame(width: radius * 2, height: radius * 2)
    }
}

/// One change, drawn on a 170 by 112 canvas.
struct PeriodScene: View {
    let sign: PeriodSign
    @Environment(\.colorScheme) private var colorScheme

    private static let size = CGSize(width: 170, height: 112)

    private var tint: Event.EventType {
        switch sign {
        case .early: return .follicular
        case .painful, .heavy: return .menstrual
        case .spotting: return .ovulation
        case .late, .light: return .luteal
        }
    }

    var body: some View {
        let isDark = colorScheme == .dark
        ZStack {
            ScenePane(tint: tint)
            Canvas { context, size in
                context.scaleBy(x: size.width / Self.size.width, y: size.height / Self.size.height)
                draw(in: &context, isDark: isDark)
            }
        }
        .aspectRatio(Self.size, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityHidden(true)
    }

    private func draw(in ctx: inout GraphicsContext, isDark: Bool) {
        let glint = isDark ? DS.Color.moon : Color.white
        switch sign {
        case .early:
            moon(&ctx, x: 54, y: 46, size: 44, isDark)
            dots(&ctx, Path { $0.move(to: CGPoint(x: 82, y: 46)); $0.addLine(to: CGPoint(x: 106, y: 46)) }, opacity: 0.7)
            dots(&ctx, circle(126, 46, 16))
            star(&ctx, 96, 20, 5, glint)
            waves(&ctx, top: 86, amplitude: 4)
        case .late:
            dots(&ctx, circle(44, 46, 16))
            dots(&ctx, Path { $0.move(to: CGPoint(x: 64, y: 46)); $0.addLine(to: CGPoint(x: 88, y: 46)) }, opacity: 0.7)
            moon(&ctx, x: 118, y: 46, size: 44, isDark)
            star(&ctx, 78, 20, 5, glint)
            waves(&ctx, top: 86, amplitude: 4)
        case .painful:
            moon(&ctx, x: 85, y: 44, size: 40, isDark)
            for i in 0..<12 {
                let angle = Double(i) * .pi / 6, length = i.isMultiple(of: 2) ? 11.0 : 6.0
                let ray = Path {
                    $0.move(to: CGPoint(x: 85 + 26 * sin(angle), y: 44 - 26 * cos(angle)))
                    $0.addLine(to: CGPoint(x: 85 + (26 + length) * sin(angle), y: 44 - (26 + length) * cos(angle)))
                }
                ctx.stroke(ray, with: .color(DS.Color.phase1.opacity(0.75)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
            waves(&ctx, top: 80, amplitude: 6, wavelength: 34)
        case .heavy:
            moon(&ctx, x: 85, y: 46, size: 66, isDark)
            star(&ctx, 28, 24, 5, glint)
            star(&ctx, 146, 30, 6, glint)
            waves(&ctx, top: 56, amplitude: 7)
        case .spotting:
            moon(&ctx, x: 28, y: 46, size: 32, isDark)
            moon(&ctx, x: 142, y: 46, size: 32, isDark)
            for (x, y, s) in [(62.0, 40.0, 5.0), (85, 50, 7), (108, 38, 5)] { star(&ctx, x, y, s, DS.Color.accent, opacity: 0.8) }
            waves(&ctx, top: 88, amplitude: 4)
        case .light:
            moon(&ctx, x: 85, y: 48, size: 26, isDark)
            star(&ctx, 48, 28, 5, glint)
            star(&ctx, 124, 34, 4, glint)
            waves(&ctx, top: 96, amplitude: 3, layers: 2...2)
        }
    }

    private func circle(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    /// The period's full moon in its light.
    private func moon(_ ctx: inout GraphicsContext, x: Double, y: Double, size: Double, _ isDark: Bool) {
        let light = isDark ? DS.Color.moon.opacity(0.35) : Color.white.opacity(0.9)
        ctx.fill(circle(x, y, size * 1.05), with: .radialGradient(Gradient(colors: [light, light.opacity(0)]), center: CGPoint(x: x, y: y),
                                                                  startRadius: 0, endRadius: size * 1.05))
        ctx.fill(circle(x, y, size / 2), with: .color(DS.Color.phase1.opacity(0.25)))
        ctx.fill(circle(x, y, size * 0.36), with: .color(DS.Color.phase1))
    }

    private func dots(_ ctx: inout GraphicsContext, _ path: Path, opacity: Double = 1) {
        ctx.stroke(path, with: .color(DS.Color.phase1.opacity(opacity)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [0.1, 5]))
    }

    private func star(_ ctx: inout GraphicsContext, _ x: Double, _ y: Double, _ size: Double, _ color: Color, opacity: Double = 0.9) {
        ctx.fill(AuraStarCanvas.glint(x: x, y: y, size: size), with: .color(color.opacity(opacity)))
    }

    private func waves(_ ctx: inout GraphicsContext, top: Double, amplitude: Double, wavelength: Double = 102, layers: ClosedRange<Int> = 0...2) {
        let height = Self.size.height
        for i in layers {
            let y = top + (height - top) * [0, 0.24, 0.48][i]
            let wave = WaveShape(amplitude: amplitude, wavelength: wavelength, phase: CGFloat(i) * 1.1 + 0.4)
                .path(in: CGRect(x: 0, y: y, width: Self.size.width, height: height - y))
            ctx.fill(wave, with: .color([DS.Color.waveBack, DS.Color.waveMid, DS.Color.sceneFront][i].opacity(WaveBackground.opacities[i])))
        }
    }
}
