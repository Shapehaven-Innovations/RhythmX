//  BasalTempCard.swift
//
//  Basal temperature on Today (Cycle and Planning): the current cycle's readings as a line, the days logged
//  only as Low, Medium or High in a band below, and a button to log.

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
                .accessibilityLabel("Log basal temperature")
            }
            Text(includesHealth
                 ? "This cycle, including readings from Apple Health. A sustained rise usually follows ovulation."
                 : "This cycle. A sustained rise usually follows ovulation.")
                .font(DS.Font.caption)
                .foregroundColor(DS.Color.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if let domain {
                if !graph.readings.isEmpty { readingsChart(domain) }
                if !graph.levels.isEmpty { levelsChart(domain) }
                legend
            } else {
                Label("Log your waking temperature, or pick Low, Medium or High. Your graph starts here.",
                      systemImage: "thermometer.medium")
                    .font(.subheadline)
                    .foregroundColor(DS.Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, DS.Spacing.sm)
            }
        }
    }

    private var legend: some View {
        FlowLayout(spacing: DS.Spacing.md) {
            if let likelyOvulation, graph.readings.contains(where: { $0.date == likelyOvulation }) {
                HStack(spacing: DS.Spacing.xs) {
                    Circle().fill(appSettings.phaseColor(for: .ovulation)).frame(width: 8, height: 8)
                    Text("Likely ovulation day")
                }
            }
            if graph.readings.count >= 2 { Text("Dashed = average") }
        }
        .font(DS.Font.micro)
        .foregroundColor(DS.Color.secondaryText)
    }

    private var ovulationText: String? {
        likelyOvulation.map { $0.formatted(.dateTime.month(.abbreviated).day()) }
    }

    /// Both charts share the days, with half a day of room at each end.
    private var domain: ClosedRange<Date>? {
        graph.dateRange.map { $0.lowerBound.addingTimeInterval(-43_200)...$0.upperBound.addingTimeInterval(237_600) }
    }

    private func readingsChart(_ domain: ClosedRange<Date>) -> some View {
        let values = graph.readings.map(\.value)
        let lower = (values.min() ?? 0) - 0.3
        let upper = (values.max() ?? 0) + 0.3
        return Chart {
            ForEach(graph.readings) { point in
                LineMark(x: .value("Day", point.date, unit: .day), y: .value("Temperature", point.value))
                    .foregroundStyle(DS.Color.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Day", point.date, unit: .day), y: .value("Temperature", point.value))
                    .foregroundStyle(point.date == likelyOvulation ? appSettings.phaseColor(for: .ovulation) : DS.Color.accent)
                    .symbolSize(point.date == likelyOvulation ? 70 : 40)
            }
            if values.count >= 2 {
                RuleMark(y: .value("Average", values.reduce(0, +) / Double(values.count)))
                    .foregroundStyle(DS.Color.secondaryText.opacity(0.4))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4]))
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
        .chartXAxis { dayAxis(labelled: graph.levels.isEmpty) }
        .frame(height: dynamicTypeSize.isAccessibilitySize ? 220 : 150)
        .accessibilityLabel("Basal temperature chart")
        .accessibilityValue("\(values.count) readings, latest \(values.last.map { String(format: "%.1f", $0) } ?? "")"
            + (ovulationText.map { ", likely ovulation \($0)" } ?? ""))
    }

    private func levelsChart(_ domain: ClosedRange<Date>) -> some View {
        Chart(graph.levels) { point in
            PointMark(x: .value("Day", point.date, unit: .day), y: .value("Level", point.level.rawValue))
                .foregroundStyle(DS.Color.accent)
                .symbol(.square)
                .symbolSize(50)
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
        .accessibilityValue(graph.levels.last.map { "\(graph.levels.count) days, latest \($0.level.title)" } ?? "")
    }

    /// One width for both charts' y labels, so a day sits at the same place in each.
    private func yLabel(_ text: String) -> some View {
        Text(text).font(.caption2).lineLimit(1).minimumScaleFactor(0.6)
            .frame(width: dynamicTypeSize.isAccessibilitySize ? 80 : 46, alignment: .trailing)
    }

    private func dayAxis(labelled: Bool) -> some AxisContent {
        let days = graph.dateRange.map { Int($0.upperBound.timeIntervalSince($0.lowerBound) / 86_400) } ?? 0
        return AxisMarks(values: .stride(by: .day, count: max(1, days / 4))) { value in
            // No label past the last day: it would be cut off at the edge.
            if labelled, let date = value.as(Date.self), let last = graph.dateRange?.upperBound, date <= last {
                AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(.caption2)
            }
            AxisGridLine()
        }
    }
}
