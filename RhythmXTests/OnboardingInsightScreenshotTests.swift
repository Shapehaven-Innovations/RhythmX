import SwiftUI
import XCTest
@testable import RhythmX

/// Writes screenshots of every onboarding page and of the daily insight pull-up at fixed animation moments
/// (rest, mid-reveal, drawing, complete) in Cycle, Planning and Menopause, in four theme and appearance pairs,
/// for a human to compare with the design. Runs only when the test runner has `RHYTHMX_SCREENSHOT_DIR`
/// (pass it as `TEST_RUNNER_RHYTHMX_SCREENSHOT_DIR=<dir>` to xcodebuild). Preview stores only; the mode,
/// theme, greeting and Plus cache are restored.
@MainActor
final class OnboardingInsightScreenshotTests: XCTestCase {

    private func window() throws -> UIWindow {
        try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow ?? ($0 as? UIWindowScene)?.windows.first }.first)
    }

    private func snap<V: View>(_ view: V, style: UIUserInterfaceStyle, name: String, folder: URL, wait: Double = 1.4) throws {
        let window = try window()
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = style
        let previous = window.rootViewController
        window.rootViewController = host
        window.makeKeyAndVisible()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try XCTUnwrap(image.pngData()).write(to: folder.appendingPathComponent("\(name).png"))
        window.rootViewController = previous
    }

    func testWritesOnboardingAndInsightScreenshotsForReview() throws {
        guard let dir = ProcessInfo.processInfo.environment["RHYTHMX_SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("set TEST_RUNNER_RHYTHMX_SCREENSHOT_DIR to write review screenshots")
        }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let settings = AppSettings()
        let saved = (settings.trackingMode, settings.themeID, settings.greetingStyleRaw,
                     AppGroup.defaults.object(forKey: PersistenceKeys.plusExpiry) as? Date)
        defer {
            settings.trackingMode = saved.0
            settings.themeID = saved.1
            settings.greetingStyleRaw = saved.2
            AppGroup.defaults.set(saved.3, forKey: PersistenceKeys.plusExpiry)
        }
        AppGroup.defaults.set(Date().addingTimeInterval(86_400 * 30), forKey: PersistenceKeys.plusExpiry)
        settings.greetingStyle = .greeting

        let calendar = Calendar.current
        var evening = calendar.dateComponents([.year, .month, .day], from: Date())
        evening.hour = 19
        let now = calendar.date(from: evening)!
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))! }

        let pairs: [(String, String, UIUserInterfaceStyle)] = [
            ("blush-light", AppTheme.blush.id, .light),
            ("blush-dark", AppTheme.blush.id, .dark),
            ("eclipse-dark", AppTheme.eclipse.id, .dark),
            ("blue-dark", AppTheme.blueMoon.id, .dark),
        ]

        // Onboarding, every page, on an empty phone.
        settings.trackingMode = .cycle
        for (suffix, themeID, style) in pairs {
            settings.themeID = themeID
            for page in OnboardingPage.allCases {
                let view = OnboardingView(initialPage: page, now: now)
                    .environmentObject(EventStore(preview: true)).environmentObject(ArchivedDataStore())
                    .environmentObject(settings).environmentObject(PurchaseStore(listensForUpdates: false))
                try snap(view, style: style, name: "onb-\(page.index + 1)--\(suffix)", folder: folder,
                         wait: page == .phases ? 2.2 : 1.4)
            }
        }
        settings.themeID = AppTheme.blush.id
        let large = OnboardingView(initialPage: .makeItYours, now: now)
            .environment(\.dynamicTypeSize, .accessibility2)
            .environmentObject(EventStore(preview: true)).environmentObject(ArchivedDataStore())
            .environmentObject(settings).environmentObject(PurchaseStore(listensForUpdates: false))
        try snap(large, style: .light, name: "onb-5--blush-light-ax2", folder: folder)

        // The mode question unpicked at the largest text size, picked (a replay starts picked), and the Settings card.
        func onboardingMode(replay: Bool) -> some View {
            OnboardingView(isReplay: replay, initialPage: .mode, now: now)
                .environmentObject(EventStore(preview: true)).environmentObject(ArchivedDataStore())
                .environmentObject(settings).environmentObject(PurchaseStore(listensForUpdates: false))
        }
        try snap(onboardingMode(replay: true), style: .light, name: "onb-2-picked--blush-light", folder: folder)
        try snap(onboardingMode(replay: false).environment(\.dynamicTypeSize, .accessibility5), style: .light,
                 name: "onb-2--blush-light-ax5", folder: folder)
        func settingsTab() -> some View {
            SettingsView()
                .environmentObject(settings).environmentObject(ArchivedDataStore())
                .environmentObject(PurchaseStore(listensForUpdates: false)).environmentObject(EventStore(preview: true))
                .environmentObject(FertileStore()).environmentObject(HealthSync()).environmentObject(CalendarSync()).environmentObject(NoteStore())
        }
        for mode in TrackingMode.allCases {
            settings.trackingMode = mode
            try snap(settingsTab(), style: mode == .planning ? .dark : .light, name: "settings-\(mode.rawValue)", folder: folder)
        }
        settings.trackingMode = .cycle
        try snap(settingsTab().environment(\.dynamicTypeSize, .accessibility2), style: .light, name: "settings-ax2", folder: folder)
        for style in [TrackingModeOptions.Style.cards, .rows] {
            let rows = ScrollView { TrackingModeOptions(selection: .menopause, style: style) { _ in }.padding(DS.Spacing.lg) }
                .defaultScrollAnchor(.bottom)
                .environment(\.dynamicTypeSize, .accessibility5)
            try snap(rows, style: .light, name: "mode-\(style)-ax5", folder: folder)
        }

        // The pull-up.
        func store(for mode: TrackingMode) -> EventStore {
            let events = EventStore(preview: true)
            switch mode {
            case .cycle:
                var generated = CycleGenerator.events(startDate: day(-25), cycleLength: 28)   // day 26, luteal
                generated[3].tags = "Symptom:Cramps, Mood:Calm"
                generated[24].tags = "Symptom:Bloating, Dietary:Sweet Craving"
                events.events = generated
            case .planning:
                events.events = CycleGenerator.events(startDate: day(-5), cycleLength: 28)     // day 6, window soon
            case .menopause:
                events.events = CycleGenerator.events(startDate: day(-60), cycleLength: 28).prefix(5).map { $0 }
                for back in 0..<50 {
                    let flashes = back % 4 == 0 ? 3 : (back % 3 == 0 ? 0 : 1)
                    guard flashes > 0 else { continue }
                    events.events.append(Event(eventType: .follicular, date: day(-back), note: "",
                                               tags: Array(repeating: "Menopause:Hot Flashes", count: flashes).joined(separator: ", "),
                                               mode: .menopause))
                }
            }
            return events
        }

        let moments: [(String, Double)] = [("rest", 0), ("reveal", 0.22), ("draw", 0.62), ("complete", 1)]
        for mode in TrackingMode.allCases {
            settings.trackingMode = mode
            let events = store(for: mode)
            let facts = InsightFacts.make(events: events.events, archivedBlocks: [], mode: mode, today: now)
            var insights = TemplateInsightWriter().insights(for: facts)
            let snapshot = PhaseWidgetSnapshot.make(events: events.events, archived: [], today: now)
            let tile: DailyInsightTile
            switch mode {
            case .cycle:
                tile = DailyInsightTile(kind: .pattern, title: "Your pattern",
                                        body: "Sweet cravings came on day 24 to 27 in 4 of your last 5 cycles. Today is day 26.",
                                        symbols: ["chart.bar"], isAI: true)
                insights.tiles.append(tile)
            case .planning:
                tile = insights.tile(.fertile) ?? insights.tiles[0]
            case .menopause:
                tile = insights.tile(.menopauseSymptoms) ?? insights.tiles[0]
            }
            let weeks = MenopauseInsights.make(events: events.events, today: now).hotFlashesPerWeek
            let model = TodayView.detailModel(tile: tile, mode: mode, events: events.events, archivedBlocks: [],
                                              insights: insights, facts: facts, snapshot: snapshot,
                                              hotFlashWeeks: weeks, sharerName: "", today: now)
            let auraPhase = mode == .menopause ? nil : snapshot.phase
            for (suffix, themeID, style) in pairs {
                settings.themeID = themeID
                for (moment, progress) in moments {
                    let root = ZStack(alignment: .top) {
                        TodayView(now: now, fixedInsights: insights)
                        Color.black.opacity(0.3).ignoresSafeArea()
                        DailyInsightDetailView(model: model, fixedProgress: progress)
                            .background(InsightSheetBackground(phase: auraPhase))
                            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous))
                            .padding(.top, 56)
                            .ignoresSafeArea(edges: .bottom)
                    }
                    .environment(\.auraPhase, auraPhase)
                    .environmentObject(events).environmentObject(ArchivedDataStore()).environmentObject(settings)
                    .environmentObject(FertileStore()).environmentObject(HealthSync())
                    try snap(root, style: style, name: "insight-\(mode.rawValue)-\(moment)--\(suffix)", folder: folder, wait: 1.0)
                }
            }
        }
    }

    /// Your energy and Possible today on the first, middle and last cycle day, fully revealed.
    func testWritesInsightSheetScreenshotsAcrossTheCycle() throws {
        guard let dir = ProcessInfo.processInfo.environment["RHYTHMX_SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("set TEST_RUNNER_RHYTHMX_SCREENSHOT_DIR to write review screenshots")
        }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = AppSettings()
        let saved = (settings.trackingMode, settings.themeID)
        defer {
            settings.trackingMode = saved.0
            settings.themeID = saved.1
        }
        settings.trackingMode = .cycle
        settings.themeID = AppTheme.blush.id

        let now = Date()
        for day in [1, 14, 28] {
            let start = Calendar.current.date(byAdding: .day, value: 1 - day, to: now.startOfDay)!
            let store = EventStore(preview: true)
            store.events = CycleGenerator.events(startDate: start, cycleLength: 28)
            let facts = InsightFacts.make(events: store.events, archivedBlocks: [], mode: .cycle, today: now)
            let insights = TemplateInsightWriter().insights(for: facts)
            let snapshot = PhaseWidgetSnapshot.make(events: store.events, archived: [], today: now)
            for kind in [DailyInsightTile.Kind.energy, .possibleToday] {
                let model = TodayView.detailModel(tile: try XCTUnwrap(insights.tile(kind)), mode: .cycle, events: store.events,
                                                  archivedBlocks: [], insights: insights, facts: facts, snapshot: snapshot,
                                                  hotFlashWeeks: [], sharerName: "", today: now)
                let view = DailyInsightDetailView(model: model, fixedProgress: 1)
                    .background(InsightSheetBackground(phase: model.phase))
                    .environmentObject(store)
                for style in [UIUserInterfaceStyle.light, .dark] {
                    try snap(view, style: style, name: "sheet-\(kind)-day\(day)-\(style == .dark ? "dark" : "light")", folder: folder)
                }
            }
        }
    }

    /// The temperature card on the first day of a new cycle, with levels only and with readings, and three days in.
    func testWritesBasalCardAfterANewPeriod() throws {
        let folder = try screenshotFolder()
        let now = Date()
        for (name, tags, day) in [("levels", ["Low BBT", "Low BBT", "Medium BBT", "High BBT"], 0), ("levels-day3", ["Low BBT", "Low BBT", "Medium BBT", "High BBT"], 2),
                                  ("readings", ["36.4", "36.35", "36.6", "36.7"], 0)] {
            let made = CycleFixture.make([28], runningStart: Calendar.current.date(byAdding: .day, value: -day, to: now.startOfDay)!, tags:
                (0..<24).map { .init(cycle: 0, day: $0 + 3, raw: "Basal Temp:\(tags[min($0 / 6, 3)])") }
                + (0..<day).map { .init(cycle: 1, day: $0 + 1, raw: "Basal Temp:Low BBT") })
            let graph = BasalTempGraph.make(events: made.events, temperatures: [], today: now,
                                            previousCycle: CycleHistory.make(events: made.events, archivedBlocks: made.blocks).cycles.last, expectedLength: 28)
            let view = BasalTempCard(graph: graph, likelyOvulation: nil, includesHealth: false) {}.auraCard().padding()
                .environmentObject(AppSettings())
            try writeScreenshot(view, style: .light, name: "basal-new-cycle-\(name)", folder: folder, height: 460)
        }
    }

    /// Your cycle, Your energy and Possible today, the period card and the flow screen: whole pages, with four
    /// finished cycles and with none, light and dark, and full at an accessibility text size.
    func testWritesInsightSheetsFullAndEmpty() throws {
        let folder = try screenshotFolder()
        let settings = AppSettings()
        let saved = (settings.trackingMode, settings.themeID)
        defer {
            settings.trackingMode = saved.0
            settings.themeID = saved.1
        }
        settings.themeID = AppTheme.blush.id

        let now = Date()
        let rich = CycleFixture.rich(today: now)
        let empty = CycleGenerator.events(startDate: Calendar.current.date(byAdding: .day, value: -21, to: now.startOfDay)!, cycleLength: 28)
        for (data, events, archived) in [("full", rich.events, rich.blocks), ("empty", empty, [])] {
            let store = EventStore(preview: true)
            store.events = events
            let flow = FlowInsights.make(events: events, archivedBlocks: archived)
            for (suffix, style, size) in [("light", UIUserInterfaceStyle.light, DynamicTypeSize.large), ("dark", .dark, .large),
                                          ("light-ax3", .light, .accessibility3)] where size == .large || data == "full" {
                let isLarge = size != .large
                for (kind, mode) in [(DailyInsightTile.Kind.cycleDay, TrackingMode.cycle), (.cycleDay, .planning), (.energy, .cycle), (.possibleToday, .cycle)] {
                    settings.trackingMode = mode
                    let facts = InsightFacts.make(events: events, archivedBlocks: archived, mode: mode, today: now)
                    let insights = TemplateInsightWriter().insights(for: facts)
                    let model = TodayView.detailModel(
                        tile: try XCTUnwrap(insights.tile(kind)), mode: mode, events: events, archivedBlocks: archived, insights: insights,
                        facts: facts, snapshot: PhaseWidgetSnapshot.make(events: events, archived: archived, today: now),
                        hotFlashWeeks: [], sharerName: "", today: now, sleep: CycleFixture.sleep(for: archived))
                    let view = DailyInsightDetailView(model: model, fixedProgress: 1)
                        .background(InsightSheetBackground(phase: model.phase))
                        .environmentObject(store).dynamicTypeSize(size)
                    try writeScreenshot(view, style: style, name: "new-\(kind)-\(mode.rawValue)-\(data)-\(suffix)", folder: folder, height: 1900, pages: isLarge ? 3 : 1)
                }
                try writeScreenshot(ScrollView { PeriodSignsCard(insights: flow).padding() }.themedPage().environment(\.auraPhase, .luteal)
                    .dynamicTypeSize(size), style: style, name: "new-period-\(data)-\(suffix)", folder: folder, height: 1400, pages: isLarge ? 3 : 1)
                let archive = ArchivedDataStore()
                archive.archivedBlocks = archived
                settings.trackingMode = .cycle
                try writeScreenshot(SettingsCycleInfoView().environmentObject(store).environmentObject(archive).environmentObject(settings)
                    .dynamicTypeSize(size), style: style, name: "new-cycles-\(data)-\(suffix)", folder: folder, height: 2300, pages: isLarge ? 3 : 1)
                try writeScreenshot(FlowDetailView(insights: flow, startsAtCare: true).dynamicTypeSize(size), style: style,
                                    name: "new-care-\(data)-\(suffix)", folder: folder)
            }
        }
        // A late period, and the day before, when low energy is already logged.
        settings.trackingMode = .cycle
        let store = EventStore(preview: true)
        store.events = rich.events
        for (name, offset, kind) in [("late", 9, DailyInsightTile.Kind.cycleDay), ("late", 9, .energy), ("logged", -1, .energy)] {
            let day = Calendar.current.date(byAdding: .day, value: offset, to: now)!
            let facts = InsightFacts.make(events: rich.events, archivedBlocks: rich.blocks, mode: .cycle, today: day)
            let insights = TemplateInsightWriter().insights(for: facts)
            let model = TodayView.detailModel(
                tile: try XCTUnwrap(insights.tile(kind)), mode: .cycle, events: rich.events, archivedBlocks: rich.blocks, insights: insights,
                facts: facts, snapshot: PhaseWidgetSnapshot.make(events: rich.events, archived: rich.blocks, today: day),
                hotFlashWeeks: [], sharerName: "", today: day)
            try writeScreenshot(DailyInsightDetailView(model: model, fixedProgress: 1).background(InsightSheetBackground(phase: model.phase))
                .environmentObject(store), style: .light, name: "new-\(kind)-\(name)", folder: folder, height: 1900)
        }
        // The other themes, drawn only while Plus is active.
        let savedPlus = AppGroup.defaults.object(forKey: PersistenceKeys.plusExpiry)
        defer { AppGroup.defaults.set(savedPlus, forKey: PersistenceKeys.plusExpiry) }
        AppGroup.defaults.set(now.addingTimeInterval(86_400), forKey: PersistenceKeys.plusExpiry)
        let facts = InsightFacts.make(events: rich.events, archivedBlocks: rich.blocks, mode: .cycle, today: now)
        let insights = TemplateInsightWriter().insights(for: facts)
        for theme in AppTheme.all where theme.id != AppTheme.blush.id {
            settings.themeID = theme.id
            for (suffix, style) in [("light", UIUserInterfaceStyle.light), ("dark", .dark)] {
                let model = TodayView.detailModel(
                    tile: try XCTUnwrap(insights.tile(.energy)), mode: .cycle, events: rich.events, archivedBlocks: rich.blocks, insights: insights,
                    facts: facts, snapshot: PhaseWidgetSnapshot.make(events: rich.events, archived: rich.blocks, today: now),
                    hotFlashWeeks: [], sharerName: "", today: now)
                try writeScreenshot(DailyInsightDetailView(model: model, fixedProgress: 1).background(InsightSheetBackground(phase: model.phase))
                    .environmentObject(store), style: style, name: "new-energy-\(theme.id)-\(suffix)", folder: folder, height: 1500)
                try writeScreenshot(ScrollView { PeriodSignsCard(insights: FlowInsights.make(events: rich.events, archivedBlocks: rich.blocks)).padding() }
                    .themedPage().environment(\.auraPhase, .luteal), style: style, name: "new-period-\(theme.id)-\(suffix)", folder: folder, height: 1000)
            }
        }
    }
}
