//  PhaseCalendarView.swift

import SwiftUI

struct PhaseCalendarView: View {
    @EnvironmentObject var eventStore: EventStore
    @EnvironmentObject var archivedDataStore: ArchivedDataStore
    @EnvironmentObject var appSettings: AppSettings
    @EnvironmentObject var fertileStore: FertileStore
    @EnvironmentObject var noteStore: NoteStore
    @Binding var selectedDate: Date?
    let forecast: CycleForecast?
    @State private var month: CalendarMonthModel
    /// The picked day as `followTimeZone` rewrote it. That is the same day, so it does not change the month on screen.
    @State private var movedDate: Date?

    init(selectedDate: Binding<Date?>, forecast: CycleForecast?, month: Date = Date()) {
        _selectedDate = selectedDate
        self.forecast = forecast
        _month = State(initialValue: CalendarMonthModel(containing: month))
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        let now = Date()
        // Worked out once per draw, not for each of the 42 cells.
        let phases = CalendarPhaseLookup.calendarPhases(events: eventStore.cycleEvents,
                                                        archivedBlocks: archivedDataStore.cycleBlocks, today: now)
        let fertileDays = fertileStore.days(events: eventStore.cycleEvents)
        let notes = Dictionary(grouping: noteStore.notes, by: \.day)
        return VStack(spacing: DS.Spacing.sm) {
            HStack {
                Text(month.title)
                    .font(DS.Font.sectionHeader)
                    .foregroundColor(DS.Color.primaryText)
                Spacer()
                Button { month = month.adding(months: -1) } label: { Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Previous month")
                Button { month = month.adding(months: 1) } label: { Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Next month")
            }
            HStack(spacing: 4) {
                ForEach(Array(month.weekdaySymbols.enumerated()), id: \.offset) { _, s in
                    Text(s).font(DS.Font.micro).foregroundColor(DS.Color.secondaryText)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(month.cells.enumerated()), id: \.offset) { _, cell in
                    if let day = cell {
                        let key = FertileWindow.dayKey(day.date)
                        dayCell(day, phase: phases[Calendar.current.startOfDay(for: day.date)],
                                isFertile: fertileDays.contains(key), notes: notes[key] ?? [])
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }
            if let note = forecast?.note {
                Text(note)
                    .font(DS.Font.caption)
                    .foregroundColor(DS.Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .cardStyle()
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in followTimeZone() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in followTimeZone() }
        // A day chosen elsewhere (after a purchase) brings its month up.
        .onChange(of: selectedDate) { _, date in
            let isMove = date != nil && date == movedDate
            movedDate = nil
            guard !isMove, let date, !month.cells.contains(where: { $0.map { Calendar.current.isDate($0.date, inSameDayAs: date) } ?? false }) else { return }
            month = CalendarMonthModel(containing: date)
        }
    }

    /// After travel the month and the open day keep their dates, so a note lands on the day she tapped.
    private func followTimeZone() {
        let now = Calendar.current
        guard now.timeZone != month.calendar.timeZone else { return }
        let selected = selectedDate.map { month.day($0, in: now) }
        month = month.moved(to: now)
        guard selected != selectedDate else { return }
        movedDate = selected
        selectedDate = selected
    }

    private func dayCell(_ day: CalendarDay, phase: Event.EventType?, isFertile fertile: Bool,
                         notes: [DayNote]) -> some View {
        let color = phase.map { appSettings.phaseColor(for: $0) }
        let isToday = Calendar.current.isDateInToday(day.date)
        let isSelected = selectedDate.map { Calendar.current.isDate($0, inSameDayAs: day.date) } ?? false
        let mark = forecast?.mark(on: day.date)
        // Logged days keep their own look; VoiceOver and the day panel still give the estimate.
        let drawn = phase == nil ? mark : nil
        let predicted = drawn == .period
        let fill: Color = switch drawn {
        case .period: appSettings.phaseColor(for: .menstrual).opacity(ForecastStyle.periodOpacity)
        case .shift: appSettings.phaseColor(for: .menstrual).opacity(ForecastStyle.shiftOpacity)
        case .fertile, nil: color?.opacity(0.22) ?? .clear
        }

        return Button {
            selectedDate = day.date
        } label: {
            Text("\(day.number)")
                .font(DS.Font.label.weight(isToday ? .bold : .regular))
                .foregroundColor(isToday ? DS.Color.onAccent : DS.Color.primaryText)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(
                    Circle().fill(isToday ? (color ?? DS.Color.accent) : fill)
                )
                .overlay(alignment: .bottom) {
                    if fertile {
                        Capsule()
                            .fill(isToday ? DS.Color.onAccent : appSettings.phaseColor(for: .ovulation))
                            .frame(width: 14, height: 3)
                            .padding(.bottom, 4)
                    } else if drawn == .fertile {
                        ForecastFertileBar(color: appSettings.phaseColor(for: .ovulation))
                            .padding(.bottom, 4)
                    }
                }
                .overlay(
                    Circle().strokeBorder(
                        predicted ? appSettings.phaseColor(for: .menstrual) : (isSelected ? DS.Color.accent : .clear),
                        style: StrokeStyle(lineWidth: isSelected ? 2 : 1.5, dash: predicted && !isSelected ? [3, 2] : [])
                    )
                )
                .overlay(alignment: .topTrailing) { noteBadge(notes) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenDay(day, phase: phase, mark: mark, isFertile: fertile, notes: notes.count))
    }

    /// The first sticker among the day's notes, or a dot when none has one.
    @ViewBuilder
    private func noteBadge(_ notes: [DayNote]) -> some View {
        if !notes.isEmpty {
            let sticker = notes.sorted { $0.createdAt < $1.createdAt }.compactMap(\.sticker).first
            ZStack {
                Circle().fill(DS.Color.cardBackground)
                    .shadow(color: .black.opacity(0.15), radius: 1.5, y: 0.5)
                if let sticker {
                    NoteStickerView(sticker: sticker, size: 12)
                } else {
                    Circle().fill(DS.Color.accent).frame(width: 5, height: 5)
                }
            }
            .frame(width: sticker == nil ? 12 : 18, height: sticker == nil ? 12 : 18)
            .offset(x: 1, y: -3)
        }
    }

    private func spokenDay(_ day: CalendarDay, phase: Event.EventType?, mark: CycleForecast.Mark?, isFertile: Bool,
                           notes: Int) -> String {
        var parts = [day.date.formatted(date: .complete, time: .omitted)]
        if let phase { parts.append(phase.displayName) }
        if mark == .period { parts.append("period likely") }
        if mark == .shift, let line = forecast?.line(for: day.date) { parts.append(line.lowercased()) }
        if isFertile {
            parts.append("fertile window")
        } else if phase == nil, mark == .fertile {
            parts.append("estimated fertile window")
        }
        if notes > 0 { parts.append(notes == 1 ? "1 note" : "\(notes) notes") }
        return parts.joined(separator: ", ")
    }
}

enum ForecastStyle {
    static let periodOpacity = 0.16
    static let shiftOpacity = 0.12
}

/// The fertile bar of a forecast cycle: dashed, where the running cycle's is solid.
struct ForecastFertileBar: View {
    let color: Color

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { _ in Capsule().fill(color).frame(width: 4, height: 3) }
        }
        .frame(width: 16)
    }
}
