//  BasalTempCard.swift
//
//  Basal temperature on Today (Cycle and Planning): the current cycle's readings as a line, the days logged
//  only as Low, Medium or High in a band below, and a button to log. The last cycle runs behind as a dashed line and
//  the days that stayed higher are shaded.

import SwiftUI
import Charts

struct BasalTempCard: View {
    let graph: BasalTempGraph
    let likelyOvulation: Date?
    let includesHealth: Bool
    let onLog: () -> Void

    @EnvironmentObject var appSettings: AppSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack {
                Text("Basal Temperature")
                    .font(DS.Font.sectionHeader)
                    .foregroundColor(DS.Color.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: onLog) {
                    Label("Log", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(DS.Color.accent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                // The tap target may reach past the title's line; the caption stays close under it.
                .padding(.vertical, -10)
                .accessibilityLabel("Log basal temperature")
            }
            Text(graph.caption(includesHealth: includesHealth))
                .font(DS.Font.caption)
                .foregroundColor(DS.Color.auraSecondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let domain {
                if !graph.readings.isEmpty || !graph.previous.isEmpty { readingsChart(domain) }
                if showsLevels { levelsChart(domain) }
                legend
            }
            if graph.isEmpty {
                Label(graph.hasPrevious ? "Log your waking temperature, or pick Low, Medium or High."
                      : "Log your waking temperature, or pick Low, Medium or High. Your graph starts here.",
                      systemImage: "thermometer.medium")
                    .font(.subheadline)
                    .foregroundColor(DS.Color.auraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, DS.Spacing.sm)
            }
        }
    }

    private var showsLevels: Bool { !graph.levels.isEmpty || !graph.previousLevels.isEmpty }

    private var legend: some View {
        FlowLayout(spacing: DS.Spacing.md) {
            if !graph.previousLevels.isEmpty {
                levelKey("This cycle", Rectangle().fill(DS.Color.accent))
                levelKey("Last cycle", Rectangle().strokeBorder(DS.Color.auraSecondaryText, lineWidth: 1.4))
            }
            if !graph.previous.isEmpty {
                key("This cycle", color: DS.Color.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                key("Last cycle", color: DS.Color.auraSecondaryText, style: Self.lastCycleStroke)
            }
            if let likelyOvulation, graph.readings.contains(where: { $0.date == likelyOvulation }) {
                HStack(spacing: DS.Spacing.xs) {
                    Circle().fill(appSettings.phaseColor(for: .ovulation)).frame(width: 8, height: 8)
                    Text("Likely ovulation day")
                }
            }
        }
        .font(.caption)
        .foregroundColor(DS.Color.auraSecondaryText)
    }

    private static let lastCycleStroke = StrokeStyle(lineWidth: 1.6, dash: [3, 4])

    private func key(_ name: String, color: Color, style: StrokeStyle) -> some View {
        HStack(spacing: 5) {
            Path { $0.move(to: CGPoint(x: 1, y: 2)); $0.addLine(to: CGPoint(x: 17, y: 2)) }
                .stroke(color, style: style)
                .frame(width: 18, height: 4)
                .accessibilityHidden(true)
            Text(name)
        }
    }

    private func levelKey(_ name: String, _ mark: some View) -> some View {
        HStack(spacing: 5) {
            mark.frame(width: 8, height: 8).accessibilityHidden(true)
            Text(name)
        }
    }

    private var ovulationText: String? {
        likelyOvulation.map { $0.formatted(.dateTime.month(.abbreviated).day()) }
    }

    /// Both charts share the days: the whole cycle, or, with no cycle logged, the days with readings and some room.
    private var domain: ClosedRange<Date>? {
        guard !graph.isEmpty || graph.hasPrevious else { return nil }
        if let cycle = graph.cycle { return cycle.start.addingTimeInterval(-21_600)...date(ofDay: cycle.length + 1, in: cycle).addingTimeInterval(21_600) }
        return graph.dateRange.map { $0.lowerBound.addingTimeInterval(-43_200)...$0.upperBound.addingTimeInterval(237_600) }
    }

    private func date(ofDay day: Int, in cycle: BasalTempGraph.CycleSpan) -> Date {
        Calendar.current.date(byAdding: .day, value: day - 1, to: cycle.start) ?? cycle.start
    }

    private func readingsChart(_ domain: ClosedRange<Date>) -> some View {
        let values = graph.readings.map(\.value)
        let all = values + graph.previous.map(\.value)
        // Fahrenheit readings need about twice the room.
        let margin = (all.max() ?? 0) > 50 ? 0.2 : 0.1
        let lower = (all.min() ?? 0) - margin
        let upper = (all.max() ?? 0) + margin
        return Chart {
            if let higher = graph.higher {
                RectangleMark(xStart: .value("Day", higher.first), xEnd: .value("Day", higher.last.addingTimeInterval(86_400)),
                              yStart: .value("Temperature", lower), yEnd: .value("Temperature", upper))
                    .foregroundStyle(DS.Color.phase4.opacity(0.16))
                    .cornerRadius(12)
            }
            ForEach(graph.previous) { point in
                LineMark(x: .value("Day", point.date, unit: .day), y: .value("Temperature", point.value), series: .value("Cycle", "Last"))
                    .foregroundStyle(DS.Color.auraSecondaryText)
                    .lineStyle(Self.lastCycleStroke)
            }
            ForEach(graph.readings) { point in
                LineMark(x: .value("Day", point.date, unit: .day), y: .value("Temperature", point.value), series: .value("Cycle", "This"))
                    .foregroundStyle(DS.Color.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineJoin: .round))
                PointMark(x: .value("Day", point.date, unit: .day), y: .value("Temperature", point.value))
                    .foregroundStyle(point.date == likelyOvulation ? appSettings.phaseColor(for: .ovulation) : DS.Color.accent)
                    .symbolSize(point.date == likelyOvulation ? 70 : 26)
            }
        }
        .chartXScale(domain: domain)
        .chartYScale(domain: lower...upper)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisValueLabel {
                    if let reading = value.as(Double.self) { yLabel(String(format: "%.1f", reading)) }
                }
                AxisGridLine()
            }
        }
        // With a levels band below, the dates are written once, under it.
        .chartXAxis { dayAxis(labelled: !showsLevels) }
        .frame(height: dynamicTypeSize.isAccessibilitySize ? 220 : 150)
        .accessibilityLabel("Basal temperature chart")
        .accessibilityValue("\(values.count) readings" + (values.last.map { ", latest \(String(format: "%.1f", $0))" } ?? "")
            + (graph.higher.map { ", higher for \($0.days) days" } ?? "")
            + (graph.previous.isEmpty ? "" : ", with your last cycle behind them")
            + (ovulationText.map { ", likely ovulation \($0)" } ?? ""))
    }

    private func levelsChart(_ domain: ClosedRange<Date>) -> some View {
        Chart {
            ForEach(graph.previousLevels) { point in
                PointMark(x: .value("Day", point.date, unit: .day), y: .value("Level", point.level.rawValue))
                    .symbol { Rectangle().strokeBorder(DS.Color.auraSecondaryText, lineWidth: 1.4).frame(width: 9, height: 9) }
            }
            ForEach(graph.levels) { point in
                PointMark(x: .value("Day", point.date, unit: .day), y: .value("Level", point.level.rawValue))
                    .foregroundStyle(DS.Color.accent)
                    .symbol(.square)
                    .symbolSize(50)
            }
        }
        .chartXScale(domain: domain)
        .chartYScale(domain: 0.5...3.5)
        .chartYAxis {
            AxisMarks(position: .leading, values: BasalTempGraph.Level.allCases.map(\.rawValue)) { value in
                AxisValueLabel {
                    if let raw = value.as(Int.self), let level = BasalTempGraph.Level(rawValue: raw) {
                        yLabel(level.title)
                    }
                }
                AxisGridLine()
            }
        }
        .chartXAxis { dayAxis(labelled: true) }
        .frame(height: dynamicTypeSize.isAccessibilitySize ? 130 : 84)
        .accessibilityLabel("Basal temperature levels")
        .accessibilityValue((graph.levels.last.map { "\(graph.levels.count) days, latest \($0.level.title)" } ?? "No days in this cycle yet")
            + (graph.previousLevels.isEmpty ? "" : ", with \(graph.previousLevels.count) days of your last cycle behind them"))
    }

    /// One width for both charts' y labels, so a day sits at the same place in each.
    private func yLabel(_ text: String) -> some View {
        Text(text).font(.caption2).lineLimit(1).minimumScaleFactor(0.6)
            .frame(width: dynamicTypeSize.isAccessibilitySize ? 80 : 46, alignment: .trailing)
    }

    /// Cycle days where a cycle is running, else dates.
    @AxisContentBuilder
    private func dayAxis(labelled: Bool) -> some AxisContent {
        if let cycle = graph.cycle {
            let days = [1, 14, cycle.length].filter { $0 <= cycle.length }
            let dates = days.map { date(ofDay: $0, in: cycle).addingTimeInterval(43_200) }
            AxisMarks(values: dates) { value in
                if labelled, days.indices.contains(value.index), value.index == 0 || days[value.index] != days[value.index - 1] {
                    AxisValueLabel(centered: false, anchor: .top) {
                        Text(value.index == 0 ? "Day 1" : "\(days[value.index])").font(.caption2).fixedSize()
                    }
                }
            }
        } else {
            let days = graph.dateRange.map { Int($0.upperBound.timeIntervalSince($0.lowerBound) / 86_400) } ?? 0
            AxisMarks(values: .stride(by: .day, count: max(1, days / 4))) { value in
                // No label past the last day: it would be cut off at the edge.
                if labelled, let date = value.as(Date.self), let last = graph.dateRange?.upperBound, date <= last {
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(.caption2)
                }
                AxisGridLine()
            }
        }
    }
}
