//  DayPanelView.swift

import SwiftUI

struct DayPanelView: View {
    let date: Date
    let forecast: CycleForecast?
    @EnvironmentObject var eventStore: EventStore
    @EnvironmentObject var archivedDataStore: ArchivedDataStore
    @EnvironmentObject var fertileStore: FertileStore
    @State private var showTagForm = false

    private var dayEvents: [Event] {
        eventStore.events.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    /// The day in a finished cycle: shown, never changed here.
    private var pastEvents: [Event] {
        archivedDataStore.cycleBlocks.flatMap { $0.groupedEvents.flatMap(\.events) }
            .filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    /// The phase the calendar paints on a day that has no event of its own (an untagged late day).
    private var paintedPhase: Event.EventType? {
        CalendarPhaseLookup.calendarPhases(events: eventStore.cycleEvents, archivedBlocks: archivedDataStore.cycleBlocks,
                                           today: Date())[Calendar.current.startOfDay(for: date)]
    }

    /// A coming day with nothing but the estimate: no switch, unless she marked the day fertile herself.
    private var isForecastDay: Bool {
        dayEvents.isEmpty && pastEvents.isEmpty && paintedPhase == nil && forecast?.mark(on: date) != nil
            && !fertileStore.isFertile(date, events: eventStore.cycleEvents)
    }

    var body: some View {
        let line = forecast?.line(for: date)
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(date.formatted(date: .complete, time: .omitted))
                .font(DS.Font.sectionHeader)
                .foregroundColor(DS.Color.primaryText)

            if let line {
                Text(line)
                    .font(DS.Font.body)
                    .foregroundColor(DS.Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if dayEvents.isEmpty, !pastEvents.isEmpty {
                ForEach(pastEvents) { ListViewRow(event: $0) }
            } else if dayEvents.isEmpty {
                if paintedPhase != nil || line == nil {
                    Text(paintedPhase.map { "\($0.displayName), later than expected. Nothing logged on this day." }
                         ?? "No cycle event on this day.")
                        .font(DS.Font.caption)
                        .foregroundColor(DS.Color.secondaryText)
                }
            } else {
                ForEach(dayEvents) { event in
                    ListViewRow(event: event)
                        .contextMenu {
                            Button(role: .destructive) { eventStore.delete(event) } label: {
                                Label("Delete event", systemImage: "trash")
                            }
                        }
                }
                PrimaryButton(title: "Add tag") { showTagForm = true }
            }

            if !isForecastDay {
                Toggle("Fertile window", isOn: Binding(
                    get: { fertileStore.isFertile(date, events: eventStore.cycleEvents) },
                    set: { on in
                        if on != fertileStore.isFertile(date, events: eventStore.cycleEvents) {
                            fertileStore.toggle(date, events: eventStore.cycleEvents)
                        }
                    }
                ))
            }
            if !isForecastDay || forecast?.mark(on: date) == .fertile {
                Text(isForecastDay ? "Not a method of birth control." : "Estimated from your logged cycle. Not a method of birth control.")
                    .font(DS.Font.caption)
                    .foregroundColor(DS.Color.secondaryText)
            }
        }
        .cardStyle()
        .sheet(isPresented: $showTagForm) { TagFormView(initialDate: date) }
    }
}
