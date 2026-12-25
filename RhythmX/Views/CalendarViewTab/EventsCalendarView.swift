//  EventsCalendarView.swift

import SwiftUI

struct EventsCalendarView: View {
    @EnvironmentObject var eventStore: EventStore
    @EnvironmentObject var archivedDataStore: ArchivedDataStore
    @EnvironmentObject var appSettings: AppSettings
    @EnvironmentObject var purchaseStore: PurchaseStore
    @EnvironmentObject var calendarSync: CalendarSync
    @EnvironmentObject var noteStore: NoteStore
    @State private var dateSelected: Date?
    @State private var noteRequest: NoteRequest?
    @State private var showNotificationPrompt = false
    @State private var showExport = false

    private var daysUntilPrediction: Int? {
        CyclePredictionService.daysUntilNextPeriod(events: eventStore.cycleEvents, archivedBlocks: archivedDataStore.cycleBlocks)
    }

    private var stats: InsightsViewModel.CycleStats {
        InsightsViewModel(
            events: eventStore.cycleEvents,
            archivedBlocks: archivedDataStore.cycleBlocks,
            appSettings: appSettings
        ).cycleStats()
    }

    /// Menopause mode has no forecast.
    private var forecast: CycleForecast? {
        guard appSettings.trackingMode != .menopause else { return nil }
        return CycleForecast.make(events: eventStore.cycleEvents, archivedBlocks: archivedDataStore.cycleBlocks, today: Date(),
                                  chosenLength: eventStore.chosenLength)
    }

    private var syncedChip: some View {
        HStack(spacing: DS.Spacing.sm) {
            Image(systemName: "calendar.badge.checkmark")
                .font(DS.Font.caption.weight(.medium))
                .foregroundColor(DS.Color.accent)
                .accessibilityHidden(true)
            Text("Synced to Apple Calendar")
                .font(DS.Font.caption.weight(.medium))
                .foregroundColor(DS.Color.primaryText)
            Spacer(minLength: 0)
        }
        .padding(.vertical, DS.Spacing.sm)
        .padding(.horizontal, DS.Spacing.md)
        .background(DS.Color.cardBackground)
        .cornerRadius(DS.Radius.chip)
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.chip)
                .stroke(DS.Color.accent.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityHint("Your cycle appears in the RhythmX calendar. Change this in Settings.")
    }

    /// Opens a note, or a new one on `day`. Adding needs Plus: without it the paywall opens first.
    private func openNote(_ note: DayNote?, on day: Date) {
        if note == nil, !purchaseStore.isPlus {
            noteStore.pendingDay = day
            purchaseStore.isPaywallPresented = true
        } else {
            noteRequest = NoteRequest(day: day, note: note)
        }
    }

    /// After the paywall closed with Plus on. The purchase may have rebuilt this tab, so the day is selected again.
    private func openNoteAfterPurchase() {
        guard let day = noteStore.dayToOpen else { return }
        noteStore.dayToOpen = nil
        dateSelected = day
        noteRequest = NoteRequest(day: day)
    }

    var body: some View {
        let forecast = forecast
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.md) {
                    if let days = daysUntilPrediction, days >= 0, days <= 3 {
                        PredictionBannerView(daysUntil: days)
                    }
                    TodayCard(stats: stats)
                    PhaseCalendarView(selectedDate: $dateSelected, forecast: forecast)
                    CalendarLegend(showsForecast: forecast != nil, showsNotes: !noteStore.notes.isEmpty)
                    if let selected = dateSelected {
                        DayPanelView(date: selected, forecast: forecast) { openNote($0, on: selected) }
                    }
                    // The only other 2.0 change on this tab: a chip while Apple Calendar sync (Plus) is on and
                    // working. Without calendar access the chip is hidden and the Settings card explains why.
                    if appSettings.calendarSyncOn && purchaseStore.isPlus && calendarSync.hasAccess && !calendarSync.accessDenied {
                        syncedChip
                    }
                }
                .padding(DS.Spacing.md)
                .padding(.bottom, DS.Spacing.xl)
            }
            .themedPage()
            .navigationTitle("Calendar")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showExport = true } label: {
                        Image(systemName: "printer").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Print calendar")
                    .accessibilityHint("Opens the printable calendar preview")
                }
            }
            .sheet(isPresented: $showExport) {
                ExportView(kind: .calendar)
            }
            .sheet(item: $noteRequest) { request in
                NoteSheet(day: request.day, note: request.note, forecast: forecast)
            }
            .onAppear(perform: openNoteAfterPurchase)
            .onChange(of: noteStore.dayToOpen) { _, _ in openNoteAfterPurchase() }
            .alert("Cycle Reminders", isPresented: $showNotificationPrompt) {
                Button("Enable") {
                    NotificationScheduler.requestPermissionIfNeeded { granted in
                        if granted {
                            UserDefaults.standard.set(true, forKey: "notificationsEnabled")
                            NotificationScheduler.scheduleCycleReminders(
                                events: eventStore.cycleEvents, archivedBlocks: archivedDataStore.cycleBlocks, mode: appSettings.trackingMode,
                                dayBefore: true, dayOf: true)
                        }
                    }
                }
                Button("Not Now", role: .cancel) {}
            } message: {
                Text("Want reminders when your next cycle is near?")
            }
            .onReceive(NotificationCenter.default.publisher(for: .rhythmxPromptNotifications)) { _ in
                showNotificationPrompt = true
            }
        }
    }
}

struct CalendarLegend: View {
    let showsForecast: Bool
    var showsNotes = false
    @EnvironmentObject var appSettings: AppSettings

    var body: some View {
        FlowLayout(spacing: DS.Spacing.md) {
            ForEach(Event.EventType.allCases) { phase in
                item(phase.rawValue.capitalized) {
                    MoonPhaseView(phase: phase.moonPhase, color: appSettings.phaseColor(for: phase), size: 12)
                }
            }
            item("Fertile window") {
                Capsule().fill(appSettings.phaseColor(for: .ovulation)).frame(width: 12, height: 3)
            }
            if showsForecast {
                let period = appSettings.phaseColor(for: .menstrual)
                item("Period likely") {
                    Circle().fill(period.opacity(ForecastStyle.periodOpacity))
                        .overlay(Circle().strokeBorder(period, style: StrokeStyle(lineWidth: 1, dash: [2, 1.5])))
                        .frame(width: 12, height: 12)
                }
                item("Could shift to") {
                    Circle().fill(period.opacity(2 * ForecastStyle.shiftOpacity)).frame(width: 12, height: 12)
                }
                item("Fertile, likely") { ForecastFertileBar(color: appSettings.phaseColor(for: .ovulation)) }
            }
            if showsNotes {
                item("Your note") { NoteStickerView(sticker: .glint, size: 13) }
            }
        }
    }

    private func item(_ name: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            swatch().accessibilityHidden(true)
            Text(name)
                .font(DS.Font.micro)
                .foregroundColor(DS.Color.secondaryText)
        }
    }
}

#Preview {
    EventsCalendarView()
        .environmentObject(EventStore(preview: true))
        .environmentObject(ArchivedDataStore())
        .environmentObject(AppSettings())
        .environmentObject(FertileStore())
        .environmentObject(NoteStore())
        .environmentObject(PurchaseStore(listensForUpdates: false))
        .environmentObject(CalendarSync())
}
