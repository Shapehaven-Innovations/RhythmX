//  ReviewPrompt.swift
//  When the app may ask for an App Store rating: after a tag is logged, once someone has logged on several
//  different days, once per version and never within `minimumDaysBetweenAsks` of the last ask. iOS decides
//  whether its prompt appears and never says so, so this records asks, not ratings. The date and version of
//  the last ask stay on the device.

import SwiftUI
import UIKit

enum ReviewPrompt {
    static let minimumLoggedDays = 5
    static let minimumDaysBetweenAsks = 120
    /// The quiet time after the last sheet has closed.
    static let delay: Duration = .seconds(1.5)

    struct Record: Equatable {
        let version: String
        let date: Date
    }

    private static let versionKey = "reviewPromptLastVersion"
    private static let dateKey = "reviewPromptLastDate"

    // MARK: - The rule

    static func shouldAsk(loggedDays: Int, version: String, last: Record?, now: Date, calendar: Calendar = .current) -> Bool {
        guard loggedDays >= minimumLoggedDays else { return false }
        guard let last else { return true }
        let days = calendar.dateComponents([.day], from: last.date, to: now).day ?? 0
        return last.version != version && days >= minimumDaysBetweenAsks
    }

    /// Different days, up to today, that hold at least one tag, live or archived.
    static func loggedDays(events: [Event], blocks: [ArchivedDataBlock], now: Date, calendar: Calendar = .current) -> Int {
        let archived = blocks.flatMap { $0.groupedEvents.flatMap(\.events) }
        let days = (events + archived)
            .filter { $0.date <= now && !TagParser.split($0.tags).isEmpty }
            .map { calendar.startOfDay(for: $0.date) }
        return Set(days).count
    }

    // MARK: - The record

    static func lastAsk(in defaults: UserDefaults = .standard) -> Record? {
        guard let version = defaults.string(forKey: versionKey),
              let date = defaults.object(forKey: dateKey) as? Date else { return nil }
        return Record(version: version, date: date)
    }

    static func recordAsk(version: String, now: Date, in defaults: UserDefaults = .standard) {
        defaults.set(version, forKey: versionKey)
        defaults.set(now, forKey: dateKey)
    }
}

/// Asks for a rating after a logged tag, once every sheet and alert has closed. Attached once, to the tab view,
/// so it covers every screen that logs. Onboarding is a different root view and never has it.
private struct ReviewPromptModifier: ViewModifier {
    let isBlocked: Bool

    @EnvironmentObject private var myEvents: EventStore
    @EnvironmentObject private var archivedDataStore: ArchivedDataStore
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @State private var logCount = 0

    func body(content: Content) -> some View {
        content
            .onReceive(myEvents.tagLogged) { logCount += 1 }
            .task(id: logCount) { await askWhenQuiet() }
            // Leaving the app ends the moment: nothing is asked on the way back in.
            .onChange(of: scenePhase) { _, phase in if phase == .background { logCount = 0 } }
    }

    private func askWhenQuiet() async {
        guard logCount > 0, !AppEntry.isRunningTests else { return }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard ReviewPrompt.shouldAsk(
            loggedDays: ReviewPrompt.loggedDays(events: myEvents.events, blocks: archivedDataStore.archivedBlocks, now: Date()),
            version: version, last: ReviewPrompt.lastAsk(), now: Date()) else { return }
        // A full quiet interval: nothing over the tabs at its start or its end.
        var wasPresented = true
        while true {
            let isPresented = Self.isSomethingPresented
            if !wasPresented && !isPresented { break }
            wasPresented = isPresented
            try? await Task.sleep(for: ReviewPrompt.delay)
            guard !Task.isCancelled else { return }
        }
        guard scenePhase == .active, !isBlocked else { return }
        ReviewPrompt.recordAsk(version: version, now: Date())
        requestReview()
    }

    /// Any sheet, alert or paywall over the tabs, whichever view presented it.
    private static var isSomethingPresented: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}

extension View {
    /// - Parameter isBlocked: something is wrong on screen (a data error), so this is no moment to ask.
    func asksForReview(isBlocked: Bool) -> some View {
        modifier(ReviewPromptModifier(isBlocked: isBlocked))
    }
}
