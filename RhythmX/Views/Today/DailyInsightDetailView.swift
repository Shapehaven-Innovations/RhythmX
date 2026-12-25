//  DailyInsightDetailView.swift
//  The daily insight pull-up a tile opens, over the phase aura with the four phase moons in the header. Your cycle
//  and Your energy have their own content; the others show the insight text revealed line by line (an Apple Intelligence tile streams its text
//  as it is written, checked as it comes, with the template text as the fallback), the "Where you are" chart
//  drawing itself, suggested tags that log in one tap, Share with the matching card, and the footers.
//  Reduce Motion shows everything at once.

import SwiftUI

/// Everything the pull-up shows, built by Today from the same stores the tile was written from.
struct DailyInsightDetailModel: Identifiable {
    let tile: DailyInsightTile
    let content: InsightDetailContent
    let facts: InsightFacts
    let mode: TrackingMode
    let phase: Event.EventType?
    let today: Date
    let shareCard: ShareCard?
    /// Her finished cycles, on Possible today.
    var history: CycleHistory?
    /// Your cycle.
    var overview: CycleOverview?
    /// Your energy.
    var energy: EnergyStory?
    /// Light and heavy days beside Your cycle's bars.
    var flow: FlowInsights?
    /// Possible today opens at this hormone ("What is progesterone?").
    var highlight: HormoneCurve.Hormone?

    var id: String { tile.id }

    /// The template's text for this tile: shown when streaming is not possible or fails.
    var templateText: String {
        TemplateInsightWriter.tiles(for: facts).first { $0.kind == tile.kind }?.body ?? tile.body
    }
}

struct DailyInsightDetailView: View {
    let model: DailyInsightDetailModel
    let streamer: InsightTileStreaming
    /// Screenshots: render the animation at this point (0 rest, 1 complete) and do not stream.
    let fixedProgress: Double?
    /// Opens Add Tag (the main button when there is nothing to suggest).
    let onAddTag: () -> Void

    @EnvironmentObject var myEvents: EventStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var start = Date()
    @State private var text: String = ""
    @State private var isAI = false
    @State private var streaming = false
    @State private var streamEnd: Double?
    @State private var finished = false
    @State private var logged: Set<TagPick> = []
    @State private var loggedTick = 0
    @State private var shareImage: ShareCardImage?

    init(model: DailyInsightDetailModel, streamer: InsightTileStreaming = DefaultInsightTileStreamer.make(),
         fixedProgress: Double? = nil, onAddTag: @escaping () -> Void = {}) {
        self.model = model
        self.streamer = streamer
        self.fixedProgress = fixedProgress
        self.onAddTag = onAddTag
        _text = State(initialValue: model.tile.body)
        _isAI = State(initialValue: model.tile.isAI)
    }

    private var content: InsightDetailContent { model.content }

    private var reveal: InsightReveal {
        let lines = InsightReveal.estimatedLines(text.isEmpty ? model.tile.body : text, charactersPerLine: 32)
        if streaming { return InsightReveal(lineCount: lines, textEnd: .infinity) }
        return InsightReveal(lineCount: lines, textEnd: streamEnd)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    if let overview = model.overview {
                        YourCycleContent(overview: overview, flow: model.flow, palette: palette)
                        // Planning keeps the typical curves with the estimated fertile days shaded.
                        if model.mode == .planning { chartCard(elapsed: reveal.total) }
                        shareButton
                    } else if let energy = model.energy, let phase = model.phase {
                        YourEnergyContent(story: energy, phase: phase, palette: palette,
                                          isLogged: { logged.contains($0) || EnergyStory.isLogged($0, on: model.today, events: myEvents.events) },
                                          onLog: log, writer: fixedProgress == nil ? EnergySummaryWriter() : EnergySummaryWriter(availability: { false }))
                        shareButton
                    } else {
                        revealed
                    }
                    footers
                }
                .padding(.horizontal, 18)
                .padding(.top, 40)
                .padding(.bottom, 40)
                .background(InsightSheetSky(hasDisc: (model.overview != nil || model.energy != nil) && !dynamicTypeSize.isAccessibilitySize))
            }
            .scrollIndicators(.hidden)
            .onAppear {
                if model.highlight != nil { proxy.scrollTo(HormoneLogsCards.meaningsID, anchor: .top) }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(38)
        .presentationBackground { InsightSheetBackground(phase: model.phase) }
        .sensoryFeedback(.success, trigger: loggedTick)
        .sensoryFeedback(.impact(weight: .light), trigger: finished)
        .onAppear {
            start = Date()
            renderShareImage()
        }
        .task { await runStream() }
        .task(id: streaming) { await finishLater() }
    }

    private var palette: AuraPalette {
        AuraPalette.make(phase: model.phase, theme: DS.Theme.current, isDark: colorScheme == .dark,
                         hour: Calendar.current.component(.hour, from: model.today))
    }

    /// The sheets that open with the day's text: it reveals line by line, then the chart draws itself.
    private var revealed: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: finished || fixedProgress != nil)) { timeline in
            let elapsed = elapsed(at: timeline.date)
            VStack(alignment: .leading, spacing: 20) {
                if isAI {
                    Label(streaming ? "Writing on this device" : "Written on this device", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(DS.Color.accent)
                        .rhythmBreatheSymbol(isActive: streaming && !reduceMotion)
                }
                InsightRevealText(text: text, elapsed: elapsed, reveal: reveal, streaming: streaming,
                                  sweep: (timeline.date.timeIntervalSinceReferenceDate / 1.4).truncatingRemainder(dividingBy: 1))
                if model.tile.kind == .possibleToday, let history = model.history,
                   case let .hormones(day, length, _) = content.chart {
                    HormoneLogsCards(day: day, length: length, picks: TagFormLogic.headlineSymptoms(for: model.phase),
                                     history: history, highlight: model.highlight, progress: reveal.curveProgress(at: elapsed))
                } else if content.chart != .none {
                    chartCard(elapsed: elapsed)
                }
                chips(progress: reveal.chipsProgress(at: elapsed))
                actions
            }
        }
    }

    // MARK: - Timeline

    private func elapsed(at date: Date) -> Double {
        if let fixedProgress { return reveal.elapsed(forProgress: fixedProgress) }
        if reduceMotion { return streaming ? 0 : reveal.total }
        return date.timeIntervalSince(start)
    }

    /// Stops the timeline once everything has played (not while text streams).
    private func finishLater() async {
        guard fixedProgress == nil, !streaming else { return }
        finished = false
        let remaining = reveal.total - Date().timeIntervalSince(start)
        if remaining > 0 { try? await Task.sleep(for: .seconds(remaining + 0.1)) }
        guard !Task.isCancelled, !streaming else { return }
        finished = true
    }

    /// An Apple Intelligence tile writes its text again as the sheet opens, streaming; anything that fails a
    /// check shows the template text, revealed from the start.
    private func runStream() async {
        guard fixedProgress == nil, model.tile.isAI, streamer.isAvailable,
              InsightTileStreamRunner.streams(kind: model.tile.kind, facts: model.facts) else { return }
        streaming = true
        text = ""
        let result = await InsightTileStreamRunner.run(streamer: streamer, kind: model.tile.kind, facts: model.facts,
                                                       fallback: model.templateText) { partial in
            text = partial
        }
        text = result.text
        isAI = result.isAI
        if result.isAI {
            streamEnd = Date().timeIntervalSince(start)
        } else {
            streamEnd = nil
            start = Date().addingTimeInterval(-InsightReveal.settle * 0.5)
        }
        streaming = false
    }

    // MARK: - Header

    /// The day on Your cycle; the phase and cycle day elsewhere.
    private var headerLine: String {
        model.overview == nil ? content.eyebrow : model.today.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private var header: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let line = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                line {
                    PhaseMoonsRow(active: model.mode == .menopause ? nil : model.phase, spacing: 8)
                    Text(headerLine)
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(DS.Color.auraSecondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 3)
                Text(content.title)
                    .font(.largeTitle.bold())
                    .foregroundColor(DS.Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundColor(DS.Color.accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(DS.Color.cardBackground).shadow(color: CardSurface.shadow, radius: 8, y: 4))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }

    // MARK: - Chart

    private func chartCard(elapsed: Double) -> some View {
        let isTrend: Bool = { if case .menopauseTrend = content.chart { return true }; return false }()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(isTrend ? InsightDetailContent.trendTitle : InsightDetailContent.curveTitle)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(DS.Color.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !isTrend {
                    Text("Typical pattern")
                        .font(.caption)
                        .foregroundColor(DS.Color.auraSecondaryText)
                }
            }
            InsightCurveChart(chart: content.chart, progress: reveal.curveProgress(at: elapsed),
                              glow: reveal.glow(at: elapsed))
            if !isTrend {
                Text(showsFertileBand ? "The shaded days are your estimated fertile window. \(InsightDetailContent.curveCaption)"
                     : InsightDetailContent.curveCaption)
                    .font(.caption)
                    .foregroundColor(DS.Color.auraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .auraCard()
    }

    private var showsFertileBand: Bool {
        if case .hormones(_, _, .some) = content.chart { return true }
        return false
    }

    // MARK: - Chips

    private func chips(progress: Double) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(content.chips) { pick in
                let done = logged.contains(pick)
                Button { log(pick) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: done ? "checkmark" : TagGlyph.symbol(for: pick))
                            .foregroundColor(done ? DS.Color.accent : (model.phase?.defaultPhaseColor ?? DS.Color.accent))
                        Text(pick.value).foregroundColor(DS.Color.primaryText)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .background(Capsule().fill(DS.Color.cardBackground))
                    .overlay(Capsule().strokeBorder(DS.Color.separator.opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(done)
                .accessibilityLabel(done ? "\(pick.value), logged" : "Log \(pick.value)")
            }
        }
        .opacity(progress)
        .offset(y: (1 - progress) * 8)
    }

    // MARK: - Actions

    @ViewBuilder
    private var shareButton: some View {
        if let shareImage {
            ShareLink(item: shareImage, preview: SharePreview(shareImage.title, image: Image(uiImage: shareImage.uiImage ?? UIImage()))) {
                Text("Share")
                    .font(.headline)
                    .foregroundColor(DS.Color.accent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(DS.Color.accent.opacity(0.14)))
            }
            .accessibilityHint("Shares the \(shareImage.title) card as an image")
        }
    }

    private var actions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            shareButton
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 130)
            Button {
                if let pick = content.primaryChip { log(pick) } else { onAddTag() }
            } label: {
                Text(content.primaryChip.map { logged.contains($0) ? "Logged" : content.primaryTitle } ?? content.primaryTitle)
                    .font(.headline)
                    .foregroundColor(DS.Color.onAccent)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(DS.Color.accent))
            }
            .buttonStyle(.plain)
            .disabled(content.primaryChip.map { logged.contains($0) } ?? false)
        }
    }

    // MARK: - Footers

    private var footers: some View {
        VStack(spacing: 6) {
            if isAI && !streaming && model.overview == nil && model.energy == nil {
                Text("Written on this device with Apple Intelligence from your own tags. Nothing was sent anywhere.")
            }
            Text(InsightDetailContent.footer)
            if content.showsFertilityLine {
                Text(InsightDetailContent.fertilityFooter)
            }
        }
        .font(.caption)
        .foregroundColor(DS.Color.primaryText)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Doing

    /// Logs through `EventStore.logTag`, as the quick log card does; a tag already logged counts as done.
    private func log(_ pick: TagPick) {
        guard fixedProgress == nil else { return }
        _ = myEvents.logTag(pick.raw, on: model.today, mode: model.mode,
                            intensity: TagFormLogic.supportsIntensity(pick) ? .medium : nil)
        logged.insert(pick)
        loggedTick += 1
    }

    private func renderShareImage() {
        guard shareImage == nil, let card = model.shareCard else { return }
        let palette = colorScheme == .dark ? DS.Theme.current.dark : DS.Theme.current.light
        shareImage = ShareCardView.pngData(for: card, palette: palette, isDark: colorScheme == .dark).map {
            ShareCardImage(id: card.id, fileName: card.fileName, title: card.pickerTitle,
                           accessibilityDescription: card.accessibilityDescription, png: $0)
        }
    }
}
