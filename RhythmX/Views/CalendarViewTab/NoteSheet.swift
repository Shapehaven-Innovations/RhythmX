//  NoteSheet.swift
//  Adds, edits or deletes one calendar note. Without Plus a note already there can be read and deleted.

import SwiftUI

/// What the Calendar opens the sheet for.
struct NoteRequest: Identifiable {
    let id = UUID()
    let day: Date
    var note: DayNote?
}

enum NoteAccess {
    case edit, readOnly

    static func make(isPlus: Bool) -> NoteAccess { isPlus ? .edit : .readOnly }
}

struct NoteSheet: View {
    @EnvironmentObject private var noteStore: NoteStore
    @EnvironmentObject private var purchaseStore: PurchaseStore
    @EnvironmentObject private var appSettings: AppSettings
    @EnvironmentObject private var calendarSync: CalendarSync
    @Environment(\.dismiss) private var dismiss

    private let day: Date
    private let original: DayNote?
    private let forecast: CycleForecast?
    @State private var draft: DayNote
    @State private var confirmsDelete = false
    @State private var confirmsDiscard = false
    @State private var remindersDenied = false

    /// The count shows once the limit is near.
    private static let countShownFrom = 180

    init(day: Date, note: DayNote?, forecast: CycleForecast?) {
        self.day = day
        self.original = note
        self.forecast = forecast
        _draft = State(initialValue: note ?? DayNote(on: day, text: ""))
    }

    private var access: NoteAccess { .make(isPlus: purchaseStore.isPlus) }
    private var canSave: Bool { !DayNote.cleaned(draft.text).isEmpty }
    private var hasChanges: Bool {
        guard access == .edit else { return false }
        guard let original else { return canSave || draft.sticker != nil }
        return draft != original
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                header
                if let line = forecast?.line(for: day) { forecastCard(line) }
                if access == .edit {
                    noteCard
                    stickerCard
                    if showsSwitches { switchesCard }
                    PrimaryButton(title: "Save note", action: save, isDisabled: !canSave)
                } else {
                    readOnlyCard
                }
                if original != nil {
                    Button("Delete note", role: .destructive) { confirmsDelete = true }
                        .font(DS.Font.label.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .confirmationDialog("Delete this note?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                            Button("Delete note", role: .destructive, action: delete)
                        }
                }
            }
            .padding(DS.Spacing.md)
            .padding(.top, DS.Spacing.sm)
        }
        .scrollDismissesKeyboard(.interactively)
        .themedPage()
        .tint(DS.Color.accent)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(hasChanges)
        .onAppear(perform: checkReminderAccess)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(day.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(DS.Font.caption.weight(.medium))
                    .textCase(.uppercase)
                    .foregroundColor(DS.Color.secondaryText)
                Text(access == .readOnly ? "Your note" : (original == nil ? "Add a note" : "Edit note"))
                    .font(.title.bold())
                    .foregroundColor(DS.Color.primaryText)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            Button {
                if hasChanges { confirmsDiscard = true } else { dismiss() }
            } label: {
                Image(systemName: "xmark")
                    .font(DS.Font.label.weight(.semibold))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundColor(DS.Color.primaryText)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(DS.Color.accent.opacity(0.10)))
            }
            .accessibilityLabel("Close")
            .confirmationDialog(original == nil ? "Discard this note?" : "Discard your changes?",
                                isPresented: $confirmsDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
    }

    private func forecastCard(_ line: String) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            let phase: Event.EventType = forecast?.mark(on: day) == .fertile ? .ovulation : .menstrual
            MoonPhaseView(phase: phase.moonPhase, color: appSettings.phaseColor(for: phase), size: 28)
            Text(line)
                .font(DS.Font.label.weight(.medium))
                .foregroundColor(DS.Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .cardStyle()
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Note").font(DS.Font.sectionHeader).foregroundColor(DS.Color.primaryText)
            TextField("What to remember", text: $draft.text, axis: .vertical)
                .font(DS.Font.body)
                .foregroundColor(DS.Color.primaryText)
                .lineLimit(3...8)
                .padding(DS.Spacing.md)
                .background(RoundedRectangle(cornerRadius: DS.Radius.button).fill(DS.Color.accent.opacity(0.08)))
                .accessibilityLabel("Note")
                .onChange(of: draft.text) { _, text in
                    if text.count > DayNote.maxLength { draft.text = String(text.prefix(DayNote.maxLength)) }
                }
            if draft.text.count >= Self.countShownFrom {
                Text("\(draft.text.count) of \(DayNote.maxLength)")
                    .font(DS.Font.caption)
                    .foregroundColor(DS.Color.secondaryText)
                    .accessibilityLabel("\(draft.text.count) of \(DayNote.maxLength) characters")
            }
        }
        .cardStyle()
    }

    private var stickerCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Sticker").font(DS.Font.sectionHeader).foregroundColor(DS.Color.primaryText)
            Text("Optional. Shows on the day in your calendar.")
                .font(DS.Font.caption)
                .foregroundColor(DS.Color.secondaryText)
            HStack(spacing: DS.Spacing.sm) {
                ForEach(NoteSticker.allCases, id: \.self, content: stickerButton)
            }
        }
        .cardStyle()
    }

    private func stickerButton(_ sticker: NoteSticker) -> some View {
        let isOn = draft.sticker == sticker
        let shape = RoundedRectangle(cornerRadius: DS.Radius.button)
        return Button { draft.sticker = isOn ? nil : sticker } label: {
            NoteStickerView(sticker: sticker, size: 26)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(shape.fill(isOn ? DS.Color.accent.opacity(0.10) : .clear))
                .overlay(shape.strokeBorder(isOn ? DS.Color.accent : DS.Color.separator, lineWidth: isOn ? 2 : 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sticker.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var canRemind: Bool { NotificationScheduler.canRemind(day: day) }
    private var isSyncing: Bool {
        appSettings.calendarSyncOn && calendarSync.hasAccess && !calendarSync.accessDenied
            && CalendarSyncPlanner.reachesNotes(on: day, today: Date())
    }
    private var showsSwitches: Bool { canRemind || isSyncing }

    private var switchesCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if canRemind {
                switchRow("Remind me", "The day before, 8:00 AM", isOn: Binding(get: { draft.remindsDayBefore }, set: setReminder))
                if remindersDenied {
                    Text("Notifications are off for RhythmX. You can allow them in iPhone Settings.")
                        .font(DS.Font.caption)
                        .foregroundColor(DS.Color.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if canRemind && isSyncing { Divider() }
            if isSyncing {
                switchRow("Show in Apple Calendar", "Adds it to your RhythmX calendar", isOn: $draft.showsInAppleCalendar)
            }
        }
        .cardStyle()
    }

    private func switchRow(_ title: String, _ detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(DS.Font.label.weight(.semibold)).foregroundColor(DS.Color.primaryText)
                Text(detail).font(DS.Font.caption).foregroundColor(DS.Color.secondaryText)
            }
        }
        .tint(DS.Color.accent)
    }

    /// A reminder that is on (restored, or set before notifications were turned off) says so when it cannot fire.
    private func checkReminderAccess() {
        guard access == .edit, canRemind, draft.remindsDayBefore else { return }
        NotificationScheduler.requestPermissionIfNeeded { granted in
            remindersDenied = !granted
            if granted { NotificationScheduler.scheduleNoteReminders(notes: noteStore.notes) }
        }
    }

    /// Turning it on asks iOS first; refused, it goes back off and says why.
    private func setReminder(_ isOn: Bool) {
        draft.remindsDayBefore = isOn
        remindersDenied = false
        guard isOn else { return }
        NotificationScheduler.requestPermissionIfNeeded { granted in
            guard !granted else { return }
            draft.remindsDayBefore = false
            remindersDenied = true
        }
    }

    private var readOnlyCard: some View {
        HStack(alignment: .top, spacing: DS.Spacing.md) {
            if let sticker = draft.sticker { NoteStickerView(sticker: sticker, size: 28) }
            Text(draft.text)
                .font(DS.Font.body)
                .foregroundColor(DS.Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .cardStyle()
    }

    private func save() {
        noteStore.save(draft)
        dismiss()
    }

    private func delete() {
        if let original { noteStore.delete(original) }
        dismiss()
    }
}
