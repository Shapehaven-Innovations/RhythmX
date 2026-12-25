//  LogPeriodSheet.swift
//  The one Log Period sheet, opened from Today, and as "Edit period start" from Cycles (`isEdit`): the period's first day (today by
//  default, up to sixty days back, never after today or inside a Past cycle), the cycle length, what the choice
//  does in plain words, and the actions the day allows (`PeriodStartPlan.offer`): start a new cycle, or early
//  in a cycle move its start instead. The stores are changed only here, through their own archive and replace
//  calls.

import SwiftUI

struct LogPeriodSheet: View {
    @EnvironmentObject var myEvents: EventStore
    @EnvironmentObject var archivedDataStore: ArchivedDataStore
    @EnvironmentObject var appSettings: AppSettings
    @Environment(\.dismiss) private var dismiss

    /// Cycles: change the current cycle's first day or length instead of logging a new period.
    var isEdit = false
    /// Screenshots pass a fixed clock and a preselected day; the app uses the real clock and today.
    var now: Date? = nil
    var initialStart: Date? = nil
    /// Called once the cycle has been written (Today plays its haptic from this).
    var onLogged: () -> Void = {}

    @State private var start = Date()
    @State private var cycleLength = 28
    /// Once she sets the length herself, another first day no longer changes it.
    @State private var lengthEdited = false
    @State private var usedStepper = false
    @State private var didSetUp = false
    @State private var height: CGFloat = 420
    @State private var confirmsRemoval = false

    private var today: Date { now ?? Date() }
    private var mode: TrackingMode { appSettings.trackingMode }
    /// Planning keeps its own Past cycles; a period logged in Menopause (never offered) would count as Cycle.
    private var archiveMode: TrackingMode { mode == .planning ? .planning : .cycle }

    private var range: ClosedRange<Date> {
        let blocks = archivedDataStore.archivedBlocks
        let edit = isEdit ? PeriodStartPlan.editRange(events: myEvents.events, blocks: blocks, today: today) : nil
        return edit ?? PeriodStartPlan.pickerRange(today: today, blocks: blocks)
    }

    private var currentStart: Date? { PeriodStartPlan.currentCycleStart(events: myEvents.events) }
    private var currentLength: Int? {
        InsightsViewModel(events: myEvents.cycleEvents, archivedBlocks: archivedDataStore.cycleBlocks, appSettings: appSettings)
            .cycleStats(today: today).currentCycleLength
    }
    private var hasChanges: Bool { start.startOfDay != currentStart || cycleLength != currentLength }

    private var suggestedLength: Int {
        PeriodStartPlan.defaultCycleLength(events: myEvents.events, blocks: archivedDataStore.archivedBlocks,
                                           start: start, today: today)
    }

    private var offer: PeriodStartPlan.Offer {
        PeriodStartPlan.offer(events: myEvents.events, start: start, today: today)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            DatePicker("First day", selection: $start, in: range, displayedComponents: .date)
                .font(DS.Font.label.weight(.medium))
                .foregroundColor(DS.Color.primaryText)
                .tint(DS.Color.accent)
                .padding(.top, DS.Spacing.md)
                .accessibilityHint("The first day of your period, today unless it started earlier")

            Stepper(value: Binding(get: { cycleLength }, set: { cycleLength = $0; lengthEdited = true; usedStepper = true }),
                    in: PeriodStartPlan.cycleLengthRange) {
                Text("Cycle length: \(cycleLength) days")
                    .font(DS.Font.label.weight(.medium))
                    .foregroundColor(DS.Color.primaryText)
            }
            .tint(DS.Color.accent)
            .padding(.top, DS.Spacing.sm)
            .accessibilityValue("\(cycleLength) days")

            Text(isEdit ? PeriodStartPlan.editMessage(events: myEvents.events, start: start, today: today) : offer.message)
                .font(DS.Font.caption)
                .foregroundColor(DS.Color.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DS.Spacing.md)
                .animation(nil, value: start)

            VStack(spacing: DS.Spacing.sm) {
                if isEdit {
                    PrimaryButton(title: "Save changes", action: { perform(.moveStart) }, isDisabled: !hasChanges)
                    Button("Remove this period", role: .destructive) { confirmsRemoval = true }
                        .font(DS.Font.label.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                } else {
                    ForEach(Array(offer.actions.enumerated()), id: \.element) { index, action in
                        if index == 0 {
                            PrimaryButton(title: action.title) { perform(action) }
                        } else {
                            SecondaryButton(title: action.title) { perform(action) }
                        }
                    }
                }
            }
            .padding(.top, DS.Spacing.md)
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, DS.Spacing.md)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .presentationDetents([.height(height), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        // Glass with enough of the card colour that the page behind never reads through the text.
        .presentationBackground {
            ZStack {
                Rectangle().fill(.regularMaterial)
                DS.Color.cardBackground.opacity(0.82)
            }
        }
        .alert("Remove this period?", isPresented: $confirmsRemoval) {
            Button("Remove", role: .destructive) { removePeriod() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Use this if it was logged by accident. The cycle before it continues, and your tags stay on their days.")
        }
        .onAppear {
            guard !didSetUp else { return }
            didSetUp = true
            if isEdit, let currentStart {
                start = initialStart ?? currentStart
                let lengths = PeriodStartPlan.cycleLengthRange
                cycleLength = min(max(currentLength ?? 28, lengths.lowerBound), lengths.upperBound)
                lengthEdited = true
                return
            }
            start = PeriodStartPlan.clampedStart(initialStart ?? today, today: today, blocks: archivedDataStore.archivedBlocks)
            cycleLength = suggestedLength
        }
        .onChange(of: start) { _, _ in
            if !lengthEdited { cycleLength = suggestedLength }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isEdit ? "EDIT PERIOD START" : "LOG PERIOD")
                    .font(.caption.weight(.bold))
                    .tracking(1.6)
                    .foregroundColor(DS.Color.secondaryText)
                Text("When did it start?")
                    .font(.title3.weight(.semibold))
                    .foregroundColor(DS.Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            InfoButton(topic: InfoCopy.newCycle, compact: false)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.subheadline.weight(.semibold)).frame(width: 30, height: 30)
            }
            .rhythmGlassButtonStyle()
            .buttonBorderShape(.circle)
            .accessibilityLabel("Close")
        }
    }

    // MARK: - Actions

    /// Writes the plan for the chosen day through the stores' own archive and replace calls, then closes.
    private func perform(_ action: PeriodStartPlan.Offer.Action) {
        let start = min(max(start.startOfDay, range.lowerBound), range.upperBound)
        switch action {
        case .startNewCycle:
            // The cycle so far goes to Past cycles and a new cycle starts on the chosen day.
            // Tagged days a removed period left in Past cycles come back when this cycle covers them.
            let released = PeriodStartPlan.release(archivedDataStore.archivedBlocks, from: start)
            if let released { archivedDataStore.replaceAll(released.blocks) }
            let plan = PeriodStartPlan.make(events: myEvents.events + (released?.events ?? []), start: start, cycleLength: cycleLength)
            archivedDataStore.archiveCurrent(events: plan.archive, mode: archiveMode)
            myEvents.replaceAll(plan.events, estimate: .logged(start: start, shownLength: cycleLength, usedStepper: usedStepper, editing: nil))
        case .moveStart:
            // The current start was a mistake: the cycle starts again on the chosen day and nothing new is added
            // to Past cycles (the days before it join the cycle before, or only their tags are kept).
            apply(PeriodStartPlan.moveStart(events: myEvents.events, blocks: archivedDataStore.archivedBlocks,
                                            start: start, cycleLength: cycleLength),
                  estimate: .logged(start: start, shownLength: cycleLength, usedStepper: usedStepper,
                                    editing: isEdit ? myEvents.currentEstimate : nil))
        }
        finish()
    }

    private func removePeriod() {
        apply(PeriodStartPlan.removePeriod(events: myEvents.events, blocks: archivedDataStore.archivedBlocks,
                                           cycleLength: currentLength ?? 28), estimate: nil)
        // A test in the cycle that runs on places its fertile window again.
        myEvents.rephaseRunningCycle()
        finish()
    }

    private func apply(_ plan: PeriodStartPlan.MoveResult, estimate: RunningCycleEstimate?) {
        if let blocks = plan.blocks { archivedDataStore.replaceAll(blocks) }
        if !plan.newArchive.isEmpty {
            archivedDataStore.archiveCurrent(events: plan.newArchive, mode: archiveMode)
        }
        myEvents.replaceAll(plan.events, estimate: estimate)
    }

    private func finish() {
        myEvents.reloadCalendarIcons()
        NotificationScheduler.updateCycleReminders(events: myEvents, archived: archivedDataStore, settings: appSettings)
        onLogged()
        dismiss()
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            LogPeriodSheet()
                .environmentObject(EventStore(preview: true))
                .environmentObject(ArchivedDataStore())
                .environmentObject(AppSettings())
        }
}
