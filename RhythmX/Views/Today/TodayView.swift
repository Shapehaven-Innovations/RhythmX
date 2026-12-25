//  TodayView.swift
//  The first tab. The top is the home: date and the sky's moon, the greeting, this week, the breathing moon
//  with the day's headline and main action, the phase line and "My daily insights". Below it, in the same
//  scroll, everything the Insights tab had: the charts and cards per mode and the Doctor Report. The mode
//  is chosen in onboarding and in Settings.

import SwiftUI

struct TodayView: View {
    @EnvironmentObject var myEvents: EventStore
    @EnvironmentObject var archivedDataStore: ArchivedDataStore
    @EnvironmentObject var appSettings: AppSettings
    @EnvironmentObject var fertileStore: FertileStore
    @EnvironmentObject var healthSync: HealthSync
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ambientMotion) private var ambientMotion
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var tileZoom

    /// Screenshots and previews pass a fixed clock and fixed insights; the app uses the real ones.
    var now: Date? = nil
    var fixedInsights: DailyInsights? = nil

    @State private var insights: DailyInsights?
    @State private var tagForm: TagFormRoute?
    @State private var detail: DailyInsightDetailModel?
    /// "Log a Tag" in the pull-up: Add Tag opens once the sheet has gone.
    @State private var addTagAfterDetail = false
    @State private var showShare = false
    @State private var showLogPeriod = false
    @State private var periodLogCount = 0
    @State private var showSkin = false
    /// Bumped at midnight (and other significant time changes) and when the app becomes active, so the
    /// insights are written again for the new day.
    @State private var clockTick = 0

    private struct TagFormRoute: Identifiable {
        let category: TagCategory?
        var id: String { category?.rawValue ?? "any" }
    }

    // MARK: - Data

    private var today: Date { now ?? Date() }
    private var mode: TrackingMode { appSettings.trackingMode }

    private var snapshot: PhaseWidgetSnapshot {
        PhaseWidgetSnapshot.make(events: myEvents.events, archived: archivedDataStore.archivedBlocks, today: today,
                                 fertileOverrides: fertileStore.overrides)
    }

    var body: some View {
        let snapshot = snapshot
        let menopause = MenopauseInsights.make(events: myEvents.events, today: today)
        let perWeek = menopause.hotFlashesPerWeek
        let hero = TodayHero.make(mode: mode, snapshot: snapshot,
                                  fertileDays: FertileWindow.days(events: myEvents.cycleEvents, overrides: fertileStore.overrides),
                                  ovulation: mode == .planning ? PlanningInsights.make(
                                      events: myEvents.cycleEvents, overrides: fertileStore.overrides, today: today).likelyOvulation : nil,
                                  hotFlashes: (perWeek.last ?? 0, perWeek.count >= 2 ? perWeek[perWeek.count - 2] : 0),
                                  today: today)
        let palette = AuraPalette.make(phase: mode == .menopause ? nil : snapshot.phase, theme: DS.Theme.current,
                                       isDark: colorScheme == .dark, hour: Calendar.current.component(.hour, from: today))
        let periodLogged = mode != .menopause && PeriodStartPlan.isPeriodLogged(snapshot: snapshot)
        // Only Log Period locks; Log Test stays open in Planning.
        let heroLocked = periodLogged && hero.action == .logPeriod
        let skinStats = SkinStats(events: myEvents.events, archivedBlocks: archivedDataStore.archivedBlocks,
                                  today: today, window: .all)
        let todaySkin = Self.skinTags(on: today, events: myEvents.events)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(snapshot: snapshot)
                        .padding(.horizontal, DS.Spacing.md)
                        .padding(.top, DS.Spacing.xs)

                    if let greeting = GreetingProvider.text(now: today, style: appSettings.greetingStyle,
                                                            name: appSettings.greetingName) {
                        Text(greeting)
                            .font(.largeTitle.bold())
                            .foregroundColor(DS.Color.primaryText)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, DS.Spacing.md)
                    }

                    TodayWeekStripView(
                        days: TodayWeekStrip.days(events: myEvents.events, today: today, mode: mode,
                                                  nextPeriod: snapshot.nextPeriodDate,
                                                  periodLength: snapshot.averagePeriodLength ?? 5),
                        mode: mode)
                        .padding(.horizontal, DS.Spacing.sm)
                        .padding(.top, 10)

                    TodayHeroView(hero: hero, mode: mode, snapshot: snapshot,
                                  menopauseDays: TodayMenopauseWeek.dailyCounts(events: myEvents.events, today: today),
                                  palette: palette,
                                  actionTitle: heroLocked ? "Period logged" : nil,
                                  actionDisabled: heroLocked) {
                        perform(hero.action)
                    }
                    .padding(.top, DS.Spacing.sm)

                    // Planning's moon logs a test, so its period is logged here.
                    if mode == .planning {
                        Button { showLogPeriod = true } label: {
                            Text(periodLogged ? "Period logged" : "Log Period")
                                .font(DS.Font.label.weight(.semibold))
                                .foregroundStyle(periodLogged ? DS.Color.primaryText.opacity(0.75) : DS.Color.accent)
                                .padding(.horizontal, DS.Spacing.sm)
                                .frame(minHeight: 36)
                        }
                        .rhythmGlassButtonStyle()
                        .tint(DS.Color.accent)
                        .disabled(periodLogged)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.vertical, DS.Spacing.sm)
                    }

                    if let insights {
                        moodLine(insights.moodLine)
                            .padding(.horizontal, DS.Spacing.lg)
                            .padding(.top, DS.Spacing.xs)
                    }

                    tilesSection(snapshot: snapshot, weeks: perWeek)
                        .padding(.top, DS.Spacing.lg)

                    if mode == .planning || hero.isFertilityEstimate {
                        Text(PlanningInsightsView.disclaimer)
                            .font(DS.Font.caption)
                            .foregroundColor(DS.Color.secondaryText)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, DS.Spacing.md)
                            .padding(.top, DS.Spacing.sm)
                    }

                    if mode != .menopause {
                        let history = CycleHistory.make(events: myEvents.events, archivedBlocks: archivedDataStore.archivedBlocks)
                        let cards = PhaseNow.cards(history: history, overview: CycleOverview.make(
                            history: history, events: myEvents.events, snapshot: snapshot, mode: mode, today: today,
                            hidesOvulation: fertileStore.overrides.hidesEstimate == true))
                        if !cards.isEmpty {
                            PhaseNowCards(cards: cards, onOpen: open)
                                .padding(.top, DS.Spacing.lg)
                        }
                        basalTempCard(previous: history.cycles.last, expectedLength: snapshot.cycleLength)
                            .padding(.horizontal, DS.Spacing.md)
                            .padding(.top, DS.Spacing.lg)
                    }

                    SkinTodayCard(stats: skinStats, todayPhase: mode == .menopause ? nil : snapshot.phase,
                                  cycleDay: snapshot.cycleDay, mode: mode, todaySkin: todaySkin,
                                  onLog: { tagForm = TagFormRoute(category: .skin) },
                                  onDetails: { showSkin = true })
                        .padding(.horizontal, DS.Spacing.md)
                        .padding(.top, DS.Spacing.lg)

                    Text("Insights")
                        .font(.title2.bold())
                        .foregroundColor(DS.Color.primaryText)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, DS.Spacing.md)
                        .padding(.top, DS.Spacing.xl)

                    InsightsView()

                    Text(MenopauseInsightsView.disclaimer)
                        .font(DS.Font.caption)
                        .foregroundColor(DS.Color.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, DS.Spacing.lg)
                }
            }
            .scrollIndicators(.hidden)
            .themedPage(animated: true, shootingStars: true)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showShare) { ShareRhythmView() }
            .navigationDestination(isPresented: $showSkin) { SkinInsightsView(now: now) }
        }
        .sheet(item: $tagForm) { route in
            TagFormView(initialCategory: route.category)
        }
        .sheet(item: $detail, onDismiss: {
            if addTagAfterDetail {
                addTagAfterDetail = false
                tagForm = TagFormRoute(category: mode == .cycle ? nil : mode.mainCategory)
            }
        }) { model in
            DailyInsightDetailView(model: model) {
                addTagAfterDetail = true
                detail = nil
            }
            .rhythmZoomTransition(sourceID: model.tile.id, in: tileZoom)
        }
        // The first day, the length and the consequence live in the shared sheet (Cycles opens it to edit).
        .sheet(isPresented: $showLogPeriod) {
            LogPeriodSheet(now: now) { periodLogCount += 1 }
        }
        .sensoryFeedback(.success, trigger: periodLogCount)
        .task(id: insightsKey) { await loadInsights() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            clockTick += 1
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { clockTick += 1 }
        }
    }

    // MARK: - Basal temperature

    private func basalTempCard(previous: CycleHistory.Cycle?, expectedLength: Int?) -> some View {
        let planning = PlanningInsights.make(events: myEvents.cycleEvents, overrides: fertileStore.overrides, today: today,
                                             importedTemperatures: healthSync.importedTemperatures)
        // Health readings go in unfiltered too, so they still show before any cycle is logged.
        let graph = BasalTempGraph.make(events: myEvents.cycleEvents,
                                        temperatures: healthSync.importedTemperatures + planning.temperatures,
                                        today: today, previousCycle: previous, expectedLength: expectedLength)
        let healthDays = Set(healthSync.importedTemperatures.map { Calendar.current.startOfDay(for: $0.date) })
        return BasalTempCard(graph: graph,
                             likelyOvulation: planning.likelyOvulation,
                             includesHealth: graph.readings.contains { healthDays.contains($0.date) }) {
            tagForm = TagFormRoute(category: .basalTemp)
        }
        .auraCard()
    }

    // MARK: - Header

    private func header(snapshot: PhaseWidgetSnapshot) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            PhaseMoonsRow(active: mode == .menopause ? nil : snapshot.phase)
            Text("\(today.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(LunarPhase.of(today).name)")
                .font(.footnote.weight(.semibold))
                .foregroundColor(DS.Color.secondaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Button { showShare = true } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.body.weight(.semibold))
                    .foregroundColor(DS.Color.primaryText)
                    .frame(width: 44, height: 44)
            }
            .rhythmGlass(interactive: true, in: Circle())
            .accessibilityLabel("Share RhythmX")
            .accessibilityHint("Opens the Share screen")
        }
    }

    // MARK: - Mood line

    /// The day's one line from Daily insights; its first sentence in bold, as in the design.
    private func moodLine(_ line: String) -> some View {
        var text = AttributedString(line)
        text.foregroundColor = DS.Color.secondaryText
        if let end = line.range(of: ". ") {
            let first = String(line[..<end.lowerBound]) + "."
            if let range = text.range(of: first) {
                text[range].font = .body.weight(.semibold)
                text[range].foregroundColor = DS.Color.primaryText
            }
        }
        return Text(text)
            .font(.body)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Daily insights

    private func tilesSection(snapshot: PhaseWidgetSnapshot, weeks: [Int]) -> some View {
        let tiles = insights?.tiles ?? []
        let context = DailyInsightTileContext(
            phase: mode == .menopause ? nil : snapshot.phase,
            cycleDay: snapshot.cycleDay,
            fertileToday: snapshot.isFertileToday,
            fertileStartsIn: snapshot.fertileStartsIn,
            hotFlashWeeks: weeks,
            sleepHours: SleepInsights.make(summary: healthSync.importedSleep, today: today).averageHours)
        return VStack(alignment: .leading, spacing: 10) {
            Text("My daily insights")
                .font(.title2.weight(.semibold))
                .foregroundColor(DS.Color.primaryText)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, DS.Spacing.md)

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) {
                    ForEach(tiles) { tile in tileButton(tile, context: context, stacked: true) }
                }
                .padding(.horizontal, DS.Spacing.md)
            } else {
                // Read once here: the scroll transition closure below is Sendable and cannot touch main actor state.
                let motionReduced = reduceMotion
                ScrollView(.horizontal) {
                    // One low rate clock floats every tile, and only while `ambientMotion` allows it.
                    TimelineView(.animation(minimumInterval: AmbientMotion.minimumInterval, paused: !ambientMotion)) { timeline in
                        let t = ambientMotion ? timeline.date.timeIntervalSinceReferenceDate : nil
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                                tileButton(tile, context: context, stacked: false)
                                    .offset(y: AmbientMotion.floatOffset(index: index, at: t))
                                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                        content
                                            .offset(y: motionReduced ? 0 : abs(phase.value) * 6)
                                            .scaleEffect(motionReduced ? 1 : 1 - abs(phase.value) * 0.04)
                                    }
                            }
                        }
                        .padding(.vertical, DS.Spacing.sm)
                    }
                }
                .contentMargins(.horizontal, DS.Spacing.md, for: .scrollContent)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
    }

    private func tileButton(_ tile: DailyInsightTile, context: DailyInsightTileContext, stacked: Bool) -> some View {
        Button {
            if tile.kind == .logPrompt {
                tagForm = TagFormRoute(category: mode == .cycle ? nil : mode.mainCategory)
            } else {
                detail = detailModel(for: tile, facts: facts, hotFlashWeeks: context.hotFlashWeeks)
            }
        } label: {
            DailyInsightTileView(tile: tile, context: context, stacked: stacked)
        }
        .buttonStyle(TilePressStyle())
        .rhythmZoomSource(id: tile.id, in: tileZoom)
    }

    /// The facts of the day, from the same stores the tiles were written from.
    private var facts: InsightFacts {
        InsightFacts.make(events: myEvents.events, archivedBlocks: archivedDataStore.archivedBlocks,
                          mode: mode, today: today, fertileOverrides: fertileStore.overrides,
                          sleepSummary: healthSync.importedSleep)
    }

    private func detailModel(for tile: DailyInsightTile, facts: InsightFacts, hotFlashWeeks: [Int] = []) -> DailyInsightDetailModel {
        Self.detailModel(tile: tile, mode: mode, events: myEvents.events,
                         archivedBlocks: archivedDataStore.archivedBlocks, insights: insights,
                         facts: facts, snapshot: snapshot, hotFlashWeeks: hotFlashWeeks,
                         sharerName: appSettings.sharerName, today: today,
                         sleep: appSettings.healthReadSleep ? healthSync.importedSleep : [:],
                         overrides: fertileStore.overrides)
    }

    /// The link on a "Your phase now" card.
    private func open(_ destination: PhaseNow.Destination) {
        let facts = facts
        switch destination {
        case .cycle:
            detail = TemplateInsightWriter.cycleDay(facts).map { detailModel(for: $0, facts: facts) }
        case .hormone(let hormone):
            guard let tile = TemplateInsightWriter.possibleToday(facts) else { return }
            var model = detailModel(for: tile, facts: facts)
            model.highlight = hormone
            detail = model
        }
    }

    static func detailModel(tile: DailyInsightTile, mode: TrackingMode, events: [Event], archivedBlocks: [ArchivedDataBlock],
                            insights: DailyInsights?, facts: InsightFacts, snapshot: PhaseWidgetSnapshot,
                            hotFlashWeeks: [Int], sharerName: String, today: Date,
                            sleep: [Date: TimeInterval] = [:],
                            overrides: FertileOverrides = FertileOverrides()) -> DailyInsightDetailModel {
        let phase = mode == .menopause ? nil : snapshot.phase
        let cycleBlocks = archivedBlocks.filter { $0.effectiveMode != .menopause }
        let modeEvents = events.filter { ($0.effectiveMode == .menopause) == (mode == .menopause) }
        let modeBlocks = archivedBlocks.filter { ($0.effectiveMode == .menopause) == (mode == .menopause) }
        let choices = QuickLogCardLogic.choices(mode: mode, phase: phase, events: events,
                                                history: TagFormLogic.historyTags(phase: phase, blocks: cycleBlocks),
                                                today: today, limit: InsightDetailContent.maxChips)
        let patternPick = PatternFinder.allFindings(events: modeEvents, archivedBlocks: modeBlocks, mode: mode, today: today, calendar: .current)
            .first { InsightFacts.isSurfaceable(raw: $0.tag) }
            .flatMap { TagLibrary.isRetired(raw: $0.tag) ? nil : TagFormLogic.pick(fromRaw: $0.tag) }
        let loggedToday = Set(modeEvents.filter { Calendar.current.isDate($0.date, inSameDayAs: today) }
            .flatMap { TagParser.split($0.tags) })
        let showsHistory = mode != .menopause && [.cycleDay, .energy, .possibleToday].contains(tile.kind)
        let history = showsHistory ? CycleHistory.make(events: events, archivedBlocks: archivedBlocks) : nil
        var symptoms = TagFormLogic.headlineSymptoms(for: phase)
        var tile = tile
        if tile.kind == .possibleToday, let history, let phase {
            // Her own logs lead: the headline, the chips and the main button name the same symptom.
            tile.body = history.possibleLine(symptoms, in: phase) ?? tile.body
            symptoms = history.ranked(symptoms, in: phase)
        }
        let leading = (tile.kind == .energy ? EnergyHistory.picks(for: phase) : symptoms)
            .filter { TagLibrary.equivalent($0.raw).isDisjoint(with: loggedToday) }
        let cards = ShareCardModel.cards(for: ShareCardInput(
            mode: mode, insights: insights ?? TemplateInsightWriter().insights(for: facts), facts: facts,
            fertileToday: snapshot.isFertileToday, fertileStartsIn: snapshot.fertileStartsIn, sharerName: sharerName))
        let window = PlanningInsights.make(events: modeEvents, overrides: overrides, today: today).fertileWindow
        let band = window.flatMap { window -> ClosedRange<Double>? in
            guard let start = snapshot.cycleStartDate?.startOfDay else { return nil }
            func day(_ date: Date) -> Double { Double((Calendar.current.dateComponents([.day], from: start, to: date).day ?? 0) + 1) }
            let band = day(window.lowerBound)...day(window.upperBound)
            // Fertile days she marked in an earlier cycle are not on this chart.
            return band.overlaps(1...Double(snapshot.cycleLength ?? 28)) ? band : nil
        }
        let content = InsightDetailContent.make(
            tile: tile, mode: mode, phase: phase, cycleDay: snapshot.cycleDay,
            cycleLength: snapshot.cycleLength ?? snapshot.averageCycleLength ?? 28, hotFlashWeeks: hotFlashWeeks,
            choices: choices, patternPick: patternPick, leadingPicks: leading, fertileBand: band, shareKinds: Set(cards.map(\.kind)))
        var model = DailyInsightDetailModel(tile: tile, content: content, facts: facts, mode: mode, phase: phase,
                                            today: today, shareCard: cards.first { $0.kind == content.shareKind }, history: history)
        if let history, let day = snapshot.cycleDay {
            if tile.kind == .cycleDay {
                model.flow = FlowInsights.make(history: history, events: events)
                model.overview = CycleOverview.make(history: history, events: events, snapshot: snapshot, mode: mode, today: today,
                                                    hidesOvulation: overrides.hidesEstimate == true)
            } else if tile.kind == .energy {
                model.energy = EnergyStory.make(history: history, cycleDay: day,
                                                cycleLength: snapshot.cycleLength ?? snapshot.averageCycleLength ?? day, sleep: sleep, today: today)
            }
        }
        return model
    }

    /// Today's skin logs (legacy acne as Face/Acne), for the skin card's face map below the minimum.
    static func skinTags(on day: Date, events: [Event], calendar: Calendar = .current) -> [SkinTag] {
        events.filter { calendar.isDate($0.date, inSameDayAs: day) }
            .flatMap { TagParser.split($0.tags) }
            .compactMap(SkinTag.parseAny)
    }

    // MARK: - Actions

    private func perform(_ action: TodayHero.Action) {
        switch action {
        case .logPeriod:   showLogPeriod = true
        case .logTest:     tagForm = TagFormRoute(category: .planning)
        case .logSymptoms: tagForm = TagFormRoute(category: .menopause)
        }
    }

    // MARK: - Loading

    /// Changes whenever the facts behind the insights could change: the day, the mode, the events, the manual
    /// fertile days, and on every midnight or return to the app (`clockTick`).
    private var insightsKey: String {
        var hasher = Hasher()
        for event in myEvents.events {
            hasher.combine(event.id)
            hasher.combine(event.tags)
            hasher.combine(event.date)
        }
        hasher.combine(archivedDataStore.archivedBlocks.count)
        hasher.combine(healthSync.importedSleep.count)
        hasher.combine(fertileStore.overrides.added.sorted())
        hasher.combine(fertileStore.overrides.removed.sorted())
        let day = Calendar.current.startOfDay(for: today).timeIntervalSince1970
        return "\(mode.rawValue)|\(day)|\(clockTick)|\(hasher.finalize())"
    }

    /// The facts are built off the main actor from value copies of the stores; the result is published here.
    private func loadInsights() async {
        if let fixedInsights { insights = fixedInsights; return }
        let events = myEvents.events
        let blocks = archivedDataStore.archivedBlocks
        let mode = mode
        let today = today
        let overrides = fertileStore.overrides
        let sleep = healthSync.importedSleep
        let (facts, cached) = await Task.detached(priority: .userInitiated) {
            let facts = InsightFacts.make(events: events, archivedBlocks: blocks, mode: mode, today: today,
                                          fertileOverrides: overrides, sleepSummary: sleep)
            return (facts, DailyInsightsService().cachedInsights(for: facts))
        }.value
        guard !Task.isCancelled else { return }
        if let cached {
            insights = cached
            return
        }
        // The template shows at once; the on-device text replaces it when it is ready.
        insights = TemplateInsightWriter().insights(for: facts)
        let written = await DailyInsightsService().insights(for: facts)
        guard !Task.isCancelled else { return }
        insights = written
    }
}

/// A gentle press for the tiles.
private struct TilePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.25), value: configuration.isPressed)
    }
}

#Preview {
    TodayView()
        .environmentObject(EventStore(preview: true))
        .environmentObject(ArchivedDataStore())
        .environmentObject(AppSettings())
        .environmentObject(FertileStore())
        .environmentObject(HealthSync())
}
